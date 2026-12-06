import Foundation
import Accelerate
import os.lock
import os.signpost

/// Fixed-capacity ambient slot for zero-allocation real-time rendering.
public enum RenderAmbientSlotType {
    case empty
    case noiseBed(NoiseColor)
    case synthesizedDrone(baseHz: Double, detuneCents: Double)
    case audioFile(PreloadedAudioBuffer)
}

public struct RenderAmbientSlot {
    public var type: RenderAmbientSlotType = .empty
    public var gain: Double = 0.0
    public var isEnabled: Bool = false

    public init(type: RenderAmbientSlotType = .empty, gain: Double = 0.0, isEnabled: Bool = false) {
        self.type = type
        self.gain = gain
        self.isEnabled = isEnabled
    }
}

/// Immutable snapshot of all DSP parameters transferred lock-free to the render thread.
public struct RenderSnapshot {
    public var stimulus: StimulusParameters
    public var outputGain: Double
    public var ambientMasterGain: Double
    public var isPlaying: Bool
    public var targetEnvelopeGain: Double   // 1.0 when playing, 0.0 when paused/stopped
    public var envelopeRampSeconds: Double
    public var sweepElapsedOffset: Double
    public var ambientSlots: (
        RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot,
        RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot
    )
    public var generation: UInt64

    public init(
        stimulus: StimulusParameters = StimulusParameters(),
        outputGain: Double = 0.25,
        ambientMasterGain: Double = 0.25,
        isPlaying: Bool = false,
        targetEnvelopeGain: Double = 0.0,
        envelopeRampSeconds: Double = 0.05,
        sweepElapsedOffset: Double = 0.0,
        ambientSlots: (
            RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot,
            RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot
        ) = (
            RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot(),
            RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot(), RenderAmbientSlot()
        ),
        generation: UInt64 = 0
    ) {
        self.stimulus = stimulus
        self.outputGain = outputGain
        self.ambientMasterGain = ambientMasterGain
        self.isPlaying = isPlaying
        self.targetEnvelopeGain = targetEnvelopeGain
        self.envelopeRampSeconds = envelopeRampSeconds
        self.sweepElapsedOffset = sweepElapsedOffset
        self.ambientSlots = ambientSlots
        self.generation = generation
    }
}

/// Pure, real-time-safe stereo DSP renderer.
/// Performs zero heap allocations, zero disk I/O, and zero blocking locks inside `render(...)`.
public final class DSPRenderer {
    public private(set) var sampleRate: Double
    public let analysisRingBuffer: StereoAnalysisRingBuffer

    // Lock for non-blocking trylock snapshot handoff
    private var snapshotLock = os_unfair_lock_s()
    private var pendingSnapshot: RenderSnapshot
    private var activeSnapshot: RenderSnapshot
    private var lastGeneration: UInt64 = 0

    // Core stimulus oscillators
    private var oscLeft = PhaseOscillator()
    private var oscRight = PhaseOscillator()
    private var oscMod = PhaseOscillator()
    private var stimulusNoise = NoiseGenerator(seed: 0x9182_7364_55AA_1101)
    private var sweepElapsedSamples: Double = 0.0

    // Ambient layer states (8 fixed slots)
    private var ambientNoise0 = NoiseGenerator(seed: 0x1001)
    private var ambientNoise1 = NoiseGenerator(seed: 0x2002)
    private var ambientNoise2 = NoiseGenerator(seed: 0x3003)
    private var ambientNoise3 = NoiseGenerator(seed: 0x4004)
    private var ambientNoise4 = NoiseGenerator(seed: 0x5005)
    private var ambientNoise5 = NoiseGenerator(seed: 0x6006)
    private var ambientNoise6 = NoiseGenerator(seed: 0x7007)
    private var ambientNoise7 = NoiseGenerator(seed: 0x8008)

    private var droneOscA = (PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator(),
                             PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator())
    private var droneOscB = (PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator(),
                             PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator())
    private var droneOscC = (PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator(),
                             PhaseOscillator(), PhaseOscillator(), PhaseOscillator(), PhaseOscillator())
    private var filePlayhead = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)

    // Smoothers
    private var envelopeSmoother = SmoothedParameter(initialValue: 0.0)
    private var outputGainSmoother = SmoothedParameter(initialValue: 0.25)
    private var stimulusGainSmoother = SmoothedParameter(initialValue: 0.35)
    private var ambientGainSmoother = SmoothedParameter(initialValue: 0.25)
    private var leftFreqSmoother = SmoothedParameter(initialValue: 197.0)
    private var rightFreqSmoother = SmoothedParameter(initialValue: 203.0)
    private var beatFreqSmoother = SmoothedParameter(initialValue: 6.0)
    private var balanceSmoother = SmoothedParameter(initialValue: 0.0)

    // Atomic-ish telemetry (written only by render thread, read by UI)
    public private(set) var lastPeakLeft: Float = 0.0
    public private(set) var lastPeakRight: Float = 0.0
    public private(set) var lastRMSLeft: Float = 0.0
    public private(set) var lastRMSRight: Float = 0.0
    public private(set) var clippingDetected: Bool = false
    public private(set) var lastRenderDurationNs: UInt64 = 0
    public private(set) var maxRenderDurationNs: UInt64 = 0
    public private(set) var overrunCount: UInt64 = 0
    public private(set) var lastBufferFrameCount: Int = 0

    public init(sampleRate: Double = 48000.0, ringBufferCapacity: Int = 16384) {
        self.sampleRate = max(8000.0, sampleRate)
        self.analysisRingBuffer = StereoAnalysisRingBuffer(capacity: ringBufferCapacity)
        let initial = RenderSnapshot()
        self.pendingSnapshot = initial
        self.activeSnapshot = initial
    }

    public func updateSampleRate(_ newSampleRate: Double) {
        let clamped = max(8000.0, newSampleRate)
        os_unfair_lock_lock(&snapshotLock)
        self.sampleRate = clamped
        os_unfair_lock_unlock(&snapshotLock)
    }

    /// Called from main/control thread to push new parameters.
    public func applySnapshot(_ snapshot: RenderSnapshot) {
        os_unfair_lock_lock(&snapshotLock)
        pendingSnapshot = snapshot
        os_unfair_lock_unlock(&snapshotLock)
    }

    /// Immediate click-free emergency ramp to zero.
    public func triggerEmergencyStop() {
        os_unfair_lock_lock(&snapshotLock)
        pendingSnapshot.isPlaying = false
        pendingSnapshot.targetEnvelopeGain = 0.0
        pendingSnapshot.envelopeRampSeconds = 0.015
        pendingSnapshot.generation &+= 1
        os_unfair_lock_unlock(&snapshotLock)
    }

    public func resetPhasesAndClipFlag() {
        oscLeft.reset()
        oscRight.reset()
        oscMod.reset()
        sweepElapsedSamples = 0.0
        clippingDetected = false
    }

    /// Real-time audio render method. Safe to call from CoreAudio/AVAudioSourceNode render thread
    /// or offline from tests/SignalValidator.
    public func render(frameCount: Int, leftOut: UnsafeMutablePointer<Float>, rightOut: UnsafeMutablePointer<Float>) {
        let tStart = DispatchTime.now().uptimeNanoseconds

        // Try-lock so the audio thread NEVER blocks waiting for the UI thread.
        if os_unfair_lock_trylock(&snapshotLock) {
            if pendingSnapshot.generation != lastGeneration {
                activeSnapshot = pendingSnapshot
                lastGeneration = activeSnapshot.generation
                configureSmoothers(for: activeSnapshot)
            }
            os_unfair_lock_unlock(&snapshotLock)
        }

        let sr = sampleRate
        lastBufferFrameCount = frameCount

        // Fast silence path when stopped and envelope has reached zero
        if envelopeSmoother.current <= 0.000001 && envelopeSmoother.target == 0.0 && !activeSnapshot.isPlaying {
            vDSP_vclr(leftOut, 1, vDSP_Length(frameCount))
            vDSP_vclr(rightOut, 1, vDSP_Length(frameCount))
            lastPeakLeft = 0.0
            lastPeakRight = 0.0
            lastRMSLeft = 0.0
            lastRMSRight = 0.0
            let elapsedNs = DispatchTime.now().uptimeNanoseconds - tStart
            lastRenderDurationNs = elapsedNs
            return
        }

        let stim = activeSnapshot.stimulus.clamped(sampleRate: sr)
        var peakL: Float = 0.0
        var peakR: Float = 0.0
        var sumSqL: Double = 0.0
        var sumSqR: Double = 0.0

        for i in 0..<frameCount {
            let env = envelopeSmoother.next()
            let outGain = outputGainSmoother.next()
            let stimGain = stimulusGainSmoother.next()
            let ambGain = ambientGainSmoother.next()
            let fL = leftFreqSmoother.next()
            let fR = rightFreqSmoother.next()
            let fBeat = beatFreqSmoother.next()
            let bal = balanceSmoother.next()

            if env <= 0.000001 && envelopeSmoother.target == 0.0 && !activeSnapshot.isPlaying {
                leftOut[i] = 0.0
                rightOut[i] = 0.0
                continue
            }

            // 1. Core Stimulus
            var sL = 0.0
            var sR = 0.0

            switch stim.kind {
            case .binaural:
                sL = oscLeft.nextSine(frequencyHz: fL, sampleRate: sr)
                sR = oscRight.nextSine(frequencyHz: fR, sampleRate: sr)

            case .pureTone:
                let sample = oscLeft.nextSample(waveform: stim.waveform, frequencyHz: fL, sampleRate: sr)
                sL = sample
                sR = sample

            case .monaural:
                let a = oscLeft.nextSine(frequencyHz: fL, sampleRate: sr)
                let b = oscRight.nextSine(frequencyHz: fR, sampleRate: sr)
                let mono = 0.5 * (a + b)
                sL = mono
                sR = mono

            case .amplitudeModulated:
                let carrier = oscLeft.nextSample(waveform: stim.waveform, frequencyHz: fL, sampleRate: sr)
                let modSine = oscMod.nextSine(frequencyHz: fBeat, sampleRate: sr)
                // Envelope ranges from (1 - depth) to 1.0
                let modEnv = 1.0 - stim.modulationDepth * 0.5 * (1.0 - modSine)
                let sample = carrier * modEnv
                sL = sample
                sR = sample

            case .isochronic:
                let carrier = oscLeft.nextSample(waveform: stim.waveform, frequencyHz: fL, sampleRate: sr)
                _ = oscMod.advance(frequencyHz: fBeat, sampleRate: sr)
                let p = oscMod.phase
                let duty = stim.pulseDutyCycle
                let pulseEnv: Double
                if p < duty && duty > 0.0 {
                    // Smooth raised-cosine (Hann) pulse to avoid clicks
                    let x = p / duty
                    pulseEnv = 0.5 * (1.0 - cos(2.0 * Double.pi * x))
                } else {
                    pulseEnv = 0.0
                }
                let sample = carrier * pulseEnv
                sL = sample
                sR = sample

            case .noise:
                let n = stimulusNoise.nextSample(color: stim.noiseColor)
                sL = n
                sR = n

            case .frequencySweep:
                let durSamples = max(1.0, stim.sweepDurationSeconds * sr)
                let t = min(1.0, sweepElapsedSamples / durSamples)
                let currentHz = stim.sweepStartHz + (stim.sweepEndHz - stim.sweepStartHz) * t
                sweepElapsedSamples += 1.0
                let sample = oscLeft.nextSample(waveform: stim.waveform, frequencyHz: currentHz, sampleRate: sr)
                sL = sample
                sR = sample

            case .silence:
                sL = 0.0
                sR = 0.0
            }

            // Apply channel balance (-1 left ... +1 right)
            let leftPan = bal > 0.0 ? (1.0 - bal) : 1.0
            let rightPan = bal < 0.0 ? (1.0 + bal) : 1.0
            sL *= leftPan * stimGain
            sR *= rightPan * stimGain

            // 2. Ambient Layers (completely independent of stimulus accuracy)
            var aL = 0.0
            var aR = 0.0
            renderAmbientSlots(sr: sr, outL: &aL, outR: &aR)
            aL *= ambGain
            aR *= ambGain

            // 3. Mix & Master Gain + Envelope
            var mixL = (sL + aL) * outGain * env
            var mixR = (sR + aR) * outGain * env

            // Detect clipping before safety limiter
            if abs(mixL) > 0.999 || abs(mixR) > 0.999 {
                clippingDetected = true
            }

            // Soft safety ceiling at 0.98
            if mixL > 0.98 { mixL = 0.98 } else if mixL < -0.98 { mixL = -0.98 }
            if mixR > 0.98 { mixR = 0.98 } else if mixR < -0.98 { mixR = -0.98 }

            let fMixL = Float(mixL)
            let fMixR = Float(mixR)
            leftOut[i] = fMixL
            rightOut[i] = fMixR

            let absL = abs(fMixL)
            let absR = abs(fMixR)
            if absL > peakL { peakL = absL }
            if absR > peakR { peakR = absR }
            sumSqL += mixL * mixL
            sumSqR += mixR * mixR
        }

        analysisRingBuffer.pushBlock(left: leftOut, right: rightOut, count: frameCount)

        lastPeakLeft = peakL
        lastPeakRight = peakR
        if frameCount > 0 {
            lastRMSLeft = Float(sqrt(sumSqL / Double(frameCount)))
            lastRMSRight = Float(sqrt(sumSqR / Double(frameCount)))
        }

        let elapsedNs = DispatchTime.now().uptimeNanoseconds - tStart
        lastRenderDurationNs = elapsedNs
        if elapsedNs > maxRenderDurationNs {
            maxRenderDurationNs = elapsedNs
        }
        let budgetNs = UInt64((Double(frameCount) / sr) * 1_000_000_000.0)
        if elapsedNs > budgetNs {
            overrunCount &+= 1
        }
    }

    private func configureSmoothers(for snapshot: RenderSnapshot) {
        let sr = sampleRate
        let paramRamp = max(1, Int(0.025 * sr)) // 25ms smooth parameter glide
        let envRamp = max(1, Int(max(0.005, snapshot.envelopeRampSeconds) * sr))

        let stim = snapshot.stimulus.clamped(sampleRate: sr)
        envelopeSmoother.setTarget(snapshot.targetEnvelopeGain, rampSamples: envRamp)
        outputGainSmoother.setTarget(min(max(snapshot.outputGain, 0.0), 1.0), rampSamples: paramRamp)
        stimulusGainSmoother.setTarget(stim.stimulusGain, rampSamples: paramRamp)
        ambientGainSmoother.setTarget(min(max(snapshot.ambientMasterGain, 0.0), 1.0), rampSamples: paramRamp)
        leftFreqSmoother.setTarget(stim.resolvedLeftHz, rampSamples: paramRamp)
        rightFreqSmoother.setTarget(stim.resolvedRightHz, rampSamples: paramRamp)
        beatFreqSmoother.setTarget(stim.resolvedBeatHz, rampSamples: paramRamp)
        balanceSmoother.setTarget(stim.channelBalance, rampSamples: paramRamp)

        if snapshot.sweepElapsedOffset == 0.0 && stim.kind == .frequencySweep && !snapshot.isPlaying {
            sweepElapsedSamples = 0.0
        }
    }

    @inline(__always)
    private func renderAmbientSlots(sr: Double, outL: inout Double, outR: inout Double) {
        renderOneSlot(activeSnapshot.ambientSlots.0, noise: &ambientNoise0, oscA: &droneOscA.0, oscB: &droneOscB.0, oscC: &droneOscC.0, playhead: &filePlayhead.0, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.1, noise: &ambientNoise1, oscA: &droneOscA.1, oscB: &droneOscB.1, oscC: &droneOscC.1, playhead: &filePlayhead.1, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.2, noise: &ambientNoise2, oscA: &droneOscA.2, oscB: &droneOscB.2, oscC: &droneOscC.2, playhead: &filePlayhead.2, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.3, noise: &ambientNoise3, oscA: &droneOscA.3, oscB: &droneOscB.3, oscC: &droneOscC.3, playhead: &filePlayhead.3, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.4, noise: &ambientNoise4, oscA: &droneOscA.4, oscB: &droneOscB.4, oscC: &droneOscC.4, playhead: &filePlayhead.4, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.5, noise: &ambientNoise5, oscA: &droneOscA.5, oscB: &droneOscB.5, oscC: &droneOscC.5, playhead: &filePlayhead.5, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.6, noise: &ambientNoise6, oscA: &droneOscA.6, oscB: &droneOscB.6, oscC: &droneOscC.6, playhead: &filePlayhead.6, sr: sr, outL: &outL, outR: &outR)
        renderOneSlot(activeSnapshot.ambientSlots.7, noise: &ambientNoise7, oscA: &droneOscA.7, oscB: &droneOscB.7, oscC: &droneOscC.7, playhead: &filePlayhead.7, sr: sr, outL: &outL, outR: &outR)
    }

    @inline(__always)
    private func renderOneSlot(
        _ slot: RenderAmbientSlot,
        noise: inout NoiseGenerator,
        oscA: inout PhaseOscillator,
        oscB: inout PhaseOscillator,
        oscC: inout PhaseOscillator,
        playhead: inout Double,
        sr: Double,
        outL: inout Double,
        outR: inout Double
    ) {
        guard slot.isEnabled, slot.gain > 0.0001 else { return }
        switch slot.type {
        case .empty:
            return
        case .noiseBed(let color):
            let n = noise.nextSample(color: color) * slot.gain
            outL += n
            outR += n
        case .synthesizedDrone(let baseHz, let detuneCents):
            let clampedBase = max(20.0, min(baseHz, sr * 0.25))
            let detuneRatio = pow(2.0, detuneCents / 1200.0)
            let fundamental = oscA.nextSine(frequencyHz: clampedBase, sampleRate: sr)
            let fifth = oscB.nextSine(frequencyHz: clampedBase * 1.5 * detuneRatio, sampleRate: sr) * 0.45
            let octave = oscC.nextSine(frequencyHz: clampedBase * 2.0 / detuneRatio, sampleRate: sr) * 0.25
            let drone = (fundamental + fifth + octave) * 0.45 * slot.gain
            outL += drone
            outR += drone
        case .audioFile(let buffer):
            let count = buffer.frameCount
            guard count > 1 else { return }
            let idx0 = Int(playhead) % count
            let idx1 = (idx0 + 1) % count
            let frac = playhead - floor(playhead)
            let l0 = Double(buffer.leftSamples[idx0])
            let l1 = Double(buffer.leftSamples[idx1])
            let r0 = Double(buffer.rightSamples[idx0])
            let r1 = Double(buffer.rightSamples[idx1])
            outL += (l0 + (l1 - l0) * frac) * slot.gain
            outR += (r0 + (r1 - r0) * frac) * slot.gain
            playhead += buffer.sampleRate / sr
            if playhead >= Double(count) {
                playhead -= Double(count)
            }
        }
    }
}

import Foundation

/// Primary auditory stimulus category.
/// Each category represents a distinct acoustic/psychoacoustic mechanism:
/// - Binaural beats require stereo headphone separation so each ear receives a slightly different frequency.
/// - Monaural beats sum two frequencies acoustically into both channels before reaching the ear.
/// - Amplitude modulation varies a single carrier's envelope sinusoidally.
/// - Isochronic pulses gate a carrier with smooth raised-cosine pulses.
public enum StimulusKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case binaural
    case pureTone
    case monaural
    case amplitudeModulated
    case isochronic
    case noise
    case frequencySweep
    case silence

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .binaural: return "Binaural Beat"
        case .pureTone: return "Pure Tone"
        case .monaural: return "Monaural Beat"
        case .amplitudeModulated: return "Amplitude Modulated"
        case .isochronic: return "Isochronic Pulse"
        case .noise: return "Noise Generator"
        case .frequencySweep: return "Frequency Sweep"
        case .silence: return "Silence"
        }
    }

    public var scientificDistinction: String {
        switch self {
        case .binaural:
            return "Independent left and right sine tones. The perceived beat arises centrally when presented separately to each ear via headphones."
        case .pureTone:
            return "Single continuous waveform presented identically to both channels."
        case .monaural:
            return "Two sine tones summed prior to output. The acoustic interference beat exists in the air/signal itself, audible even on a single speaker."
        case .amplitudeModulated:
            return "A single carrier frequency whose amplitude is smoothly modulated by a low-frequency sine envelope."
        case .isochronic:
            return "A carrier tone gated by smooth raised-cosine pulses at a regular repetition rate."
        case .noise:
            return "Stochastic broadband signal shaped by spectral slope (0, -3, or -6 dB/octave)."
        case .frequencySweep:
            return "Continuous phase-preserving frequency glide between a start and end frequency."
        case .silence:
            return "Zero-amplitude stimulus condition, useful as a baseline or rest interval."
        }
    }
}

/// Waveform shapes for pure tone generation.
public enum PureWaveform: String, Codable, CaseIterable, Identifiable, Hashable {
    case sine
    case triangle
    case square
    case sawtooth

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sine: return "Sine"
        case .triangle: return "Triangle"
        case .square: return "Square"
        case .sawtooth: return "Sawtooth"
        }
    }

    public var harmonicTradeoffNote: String {
        switch self {
        case .sine:
            return "Single fundamental frequency with no upper harmonics. Purest spectral reference."
        case .triangle:
            return "Odd harmonics only, rolling off rapidly at 1/n² (-12 dB/oct). Soft, hollow timbre; band-limited via PolyBLEP."
        case .square:
            return "Odd harmonics rolling off at 1/n (-6 dB/oct). Strong harmonic presence; band-limited via PolyBLEP to suppress aliasing."
        case .sawtooth:
            return "All integer harmonics (even and odd) rolling off at 1/n (-6 dB/oct). Brightest spectrum; band-limited via PolyBLEP."
        }
    }
}

/// Spectral noise color.
public enum NoiseColor: String, Codable, CaseIterable, Identifiable, Hashable {
    case white
    case pink
    case brownian

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .white: return "White Noise"
        case .pink: return "Pink Noise"
        case .brownian: return "Brownian Noise"
        }
    }

    public var spectralDescription: String {
        switch self {
        case .white: return "Flat power spectral density (0 dB/octave)."
        case .pink: return "Equal energy per octave (-3 dB/octave)."
        case .brownian: return "Random-walk spectrum (-6 dB/octave), warm low-frequency emphasis."
        }
    }
}

/// Input mode for binaural & monaural beat configuration.
public enum BinauralInputMode: String, Codable, CaseIterable, Identifiable, Hashable {
    case carrierAndBeat
    case independentChannels

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .carrierAndBeat: return "Carrier & Beat"
        case .independentChannels: return "Left / Right Hz"
        }
    }
}

/// Smooth fade-in and fade-out envelope configuration.
public struct EnvelopeConfig: Codable, Equatable, Hashable {
    public var fadeInSeconds: Double
    public var fadeOutSeconds: Double

    public init(fadeInSeconds: Double = 2.0, fadeOutSeconds: Double = 3.0) {
        self.fadeInSeconds = max(0.0, fadeInSeconds)
        self.fadeOutSeconds = max(0.0, fadeOutSeconds)
    }
}

/// Complete, reproducible configuration of a core auditory stimulus.
public struct StimulusParameters: Codable, Equatable, Hashable {
    public var kind: StimulusKind
    public var binauralInputMode: BinauralInputMode
    public var carrierHz: Double
    public var beatHz: Double
    public var leftHz: Double
    public var rightHz: Double
    public var waveform: PureWaveform
    public var noiseColor: NoiseColor
    public var modulationDepth: Double        // 0.0 ... 1.0
    public var pulseDutyCycle: Double         // 0.1 ... 0.9 for isochronic
    public var sweepStartHz: Double
    public var sweepEndHz: Double
    public var sweepDurationSeconds: Double
    public var channelBalance: Double         // -1.0 (left) ... 0.0 (center) ... +1.0 (right)
    public var stimulusGain: Double           // 0.0 ... 1.0 (linear amplitude)
    public var envelope: EnvelopeConfig

    public init(
        kind: StimulusKind = .binaural,
        binauralInputMode: BinauralInputMode = .carrierAndBeat,
        carrierHz: Double = 200.0,
        beatHz: Double = 6.0,
        leftHz: Double = 197.0,
        rightHz: Double = 203.0,
        waveform: PureWaveform = .sine,
        noiseColor: NoiseColor = .pink,
        modulationDepth: Double = 0.75,
        pulseDutyCycle: Double = 0.5,
        sweepStartHz: Double = 180.0,
        sweepEndHz: Double = 240.0,
        sweepDurationSeconds: Double = 60.0,
        channelBalance: Double = 0.0,
        stimulusGain: Double = 0.35,
        envelope: EnvelopeConfig = EnvelopeConfig()
    ) {
        self.kind = kind
        self.binauralInputMode = binauralInputMode
        self.carrierHz = carrierHz
        self.beatHz = beatHz
        self.leftHz = leftHz
        self.rightHz = rightHz
        self.waveform = waveform
        self.noiseColor = noiseColor
        self.modulationDepth = modulationDepth
        self.pulseDutyCycle = pulseDutyCycle
        self.sweepStartHz = sweepStartHz
        self.sweepEndHz = sweepEndHz
        self.sweepDurationSeconds = sweepDurationSeconds
        self.channelBalance = channelBalance
        self.stimulusGain = stimulusGain
        self.envelope = envelope
    }

    /// Resolved left channel frequency in Hz.
    public var resolvedLeftHz: Double {
        switch kind {
        case .binaural, .monaural:
            if binauralInputMode == .carrierAndBeat {
                return max(1.0, carrierHz - beatHz * 0.5)
            } else {
                return max(1.0, leftHz)
            }
        case .pureTone, .amplitudeModulated, .isochronic:
            return max(1.0, carrierHz)
        case .frequencySweep:
            return max(1.0, sweepStartHz)
        case .noise, .silence:
            return 0.0
        }
    }

    /// Resolved right channel frequency in Hz.
    public var resolvedRightHz: Double {
        switch kind {
        case .binaural, .monaural:
            if binauralInputMode == .carrierAndBeat {
                return max(1.0, carrierHz + beatHz * 0.5)
            } else {
                return max(1.0, rightHz)
            }
        case .pureTone, .amplitudeModulated, .isochronic:
            return max(1.0, carrierHz)
        case .frequencySweep:
            return max(1.0, sweepStartHz)
        case .noise, .silence:
            return 0.0
        }
    }

    /// Calculated absolute beat or modulation rate in Hz.
    public var resolvedBeatHz: Double {
        switch kind {
        case .binaural, .monaural:
            return abs(resolvedRightHz - resolvedLeftHz)
        case .amplitudeModulated, .isochronic:
            return max(0.0, beatHz)
        case .pureTone, .noise, .frequencySweep, .silence:
            return 0.0
        }
    }

    /// Calculated effective carrier (mean of left & right for binaural/monaural).
    public var resolvedCarrierHz: Double {
        switch kind {
        case .binaural, .monaural:
            return (resolvedLeftHz + resolvedRightHz) * 0.5
        case .pureTone, .amplitudeModulated, .isochronic:
            return max(1.0, carrierHz)
        case .frequencySweep:
            return max(1.0, sweepStartHz)
        case .noise, .silence:
            return 0.0
        }
    }

    /// Clamps numeric fields to safe technical bounds without silently mutating user intent.
    public func clamped(sampleRate: Double = 48000.0) -> StimulusParameters {
        let nyquistSafe = max(2000.0, sampleRate * 0.45)
        var copy = self
        copy.carrierHz = min(max(carrierHz, 20.0), nyquistSafe)
        copy.leftHz = min(max(leftHz, 20.0), nyquistSafe)
        copy.rightHz = min(max(rightHz, 20.0), nyquistSafe)
        copy.beatHz = min(max(beatHz, 0.0), 200.0)
        copy.modulationDepth = min(max(modulationDepth, 0.0), 1.0)
        copy.pulseDutyCycle = min(max(pulseDutyCycle, 0.1), 0.9)
        copy.sweepStartHz = min(max(sweepStartHz, 20.0), nyquistSafe)
        copy.sweepEndHz = min(max(sweepEndHz, 20.0), nyquistSafe)
        copy.sweepDurationSeconds = max(1.0, sweepDurationSeconds)
        copy.channelBalance = min(max(channelBalance, -1.0), 1.0)
        copy.stimulusGain = min(max(stimulusGain, 0.0), 1.0)
        return copy
    }

    /// Generates non-alarmist technical advisories for uncomfortable or edge-case ranges.
    public var validationWarnings: [String] {
        var warnings: [String] = []
        let carrier = resolvedCarrierHz
        let beat = resolvedBeatHz

        if kind == .binaural || kind == .monaural {
            if carrier > 0 && carrier < 80.0 {
                warnings.append("Carrier below 80 Hz may be reproduced unevenly by small headphone drivers.")
            } else if carrier > 1000.0 {
                warnings.append("Carrier above 1000 Hz is outside the typical binaural-beat fusion range and may feel fatiguing.")
            }
            if beat > 40.0 {
                warnings.append("Beat frequency above 40 Hz enters roughness/flutter perception rather than slow beating.")
            }
        }
        if kind == .pureTone && carrier > 4000.0 {
            warnings.append("High-frequency pure tones above 4 kHz can cause listening fatigue; keep output gain conservative.")
        }
        if stimulusGain > 0.75 {
            warnings.append("High stimulus gain selected. Waystation Audio cannot measure your headphone SPL; verify a comfortable listening level.")
        }
        return warnings
    }
}

/// Type of an optional ambient sound layer.
public enum AmbientLayerKind: Codable, Equatable, Hashable {
    case noiseBed(NoiseColor)
    case synthesizedDrone(baseHz: Double, detuneCents: Double)
    case audioFile(id: UUID, name: String, path: String)

    public var displayName: String {
        switch self {
        case .noiseBed(let color):
            return "\(color.displayName) Bed"
        case .synthesizedDrone(let baseHz, _):
            return String(format: "Harmonic Drone (%.1f Hz)", baseHz)
        case .audioFile(_, let name, _):
            return name
        }
    }
}

/// Independently controlled ambient layer configuration.
public struct AmbientLayerConfig: Codable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var kind: AmbientLayerKind
    public var gain: Double
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        kind: AmbientLayerKind,
        gain: Double = 0.25,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.kind = kind
        self.gain = min(max(gain, 0.0), 1.0)
        self.isEnabled = isEnabled
    }
}

import Foundation
import AVFoundation
import AudioToolbox
import CoreAudio

public enum PlaybackState: String, Equatable {
    case stopped
    case playing
    case paused
}

/// Separate ObservableObject for live signal telemetry so 15 Hz meter/FFT updates
/// only invalidate `TechnicalPanelView` when it is actually visible.
public final class AudioTelemetryStore: ObservableObject {
    @Published public var peakLeft: Float = 0.0
    @Published public var peakRight: Float = 0.0
    @Published public var rmsLeft: Float = 0.0
    @Published public var rmsRight: Float = 0.0
    @Published public var clippingDetected: Bool = false
    @Published public var waveformLeft: [Float] = [Float](repeating: 0, count: 256)
    @Published public var waveformRight: [Float] = [Float](repeating: 0, count: 256)
    @Published public var spectrumMagnitudes: [Float] = [Float](repeating: 0, count: 128)

    public init() {}

    public func reset() {
        peakLeft = 0
        peakRight = 0
        rmsLeft = 0
        rmsRight = 0
        clippingDetected = false
        waveformLeft = [Float](repeating: 0, count: 256)
        waveformRight = [Float](repeating: 0, count: 256)
        spectrumMagnitudes = [Float](repeating: 0, count: 128)
    }
}

/// Real-time audio host managing `AVAudioEngine`, `AVAudioSourceNode`, device routing,
/// configuration-change recovery, and on-demand telemetry for the Observatory UI.
public final class AudioEngineService: ObservableObject {
    @Published public private(set) var playbackState: PlaybackState = .stopped
    @Published public private(set) var currentSampleRate: Double = 48000.0
    @Published public private(set) var currentDeviceName: String = "System Default"
    @Published public private(set) var lastEngineError: String?

    public let telemetry = AudioTelemetryStore()
    public let renderer: DSPRenderer
    public let deviceManager: AudioDeviceManager

    private var engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let spectrumAnalyzer = SpectrumAnalyzer(fftSize: 1024)
    private let telemetryQueue = DispatchQueue(label: "audio.waystation.telemetry", qos: .utility)
    private var telemetryTimer: DispatchSourceTimer?
    private var isTelemetryVisible: Bool = false
    private var pendingPauseWorkItem: DispatchWorkItem?
    private var configObserver: NSObjectProtocol?

    private var preloadedBuffers: [UUID: PreloadedAudioBuffer] = [:]
    private var snapshotGeneration: UInt64 = 0
    private var activeSnapshot = RenderSnapshot()
    private var preferredDeviceUID: String?

    // Reused off-main-thread buffers for telemetry polling
    private var ringLeftScratch = [Float](repeating: 0, count: 1024)
    private var ringRightScratch = [Float](repeating: 0, count: 1024)
    private var wfLeftScratch = [Float](repeating: 0, count: 256)
    private var wfRightScratch = [Float](repeating: 0, count: 256)
    private var groupedSpectrumScratch = [Float](repeating: 0, count: 128)

    public init(deviceManager: AudioDeviceManager = AudioDeviceManager()) {
        self.deviceManager = deviceManager
        let defaultID = deviceManager.getDefaultOutputDeviceID()
        let nativeSR = deviceManager.getNominalSampleRate(deviceID: defaultID)
        self.currentSampleRate = nativeSR
        self.renderer = DSPRenderer(sampleRate: nativeSR)

        deviceManager.onRouteChanged = { [weak self] in
            self?.handleRouteOrConfigChange()
        }

        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            self?.handleRouteOrConfigChange()
        }

        rebuildAudioGraph()
    }

    deinit {
        stopTelemetryTimer()
        if let observer = configObserver {
            NotificationCenter.default.removeObserver(observer)
        }
        engine.stop()
    }

    /// Direct non-publishing RMS read for the 30fps canvas draw pass.
    public var latestRMSLevel: Double {
        Double(max(renderer.lastRMSLeft, renderer.lastRMSRight))
    }

    /// Enables or disables FFT/waveform telemetry polling based on actual panel/window visibility.
    public func setTelemetryVisible(_ visible: Bool) {
        isTelemetryVisible = visible
        updateTelemetryTimerState()
    }

    /// Selects a specific Core Audio output device by UID (or nil for system default).
    public func selectOutputDevice(uid: String?) {
        preferredDeviceUID = uid
        rebuildAudioGraph()
    }

    /// Updates live stimulus, ambient layers, and master output gain without interrupting playback.
    public func updateParameters(
        stimulus: StimulusParameters,
        ambientLayers: [AmbientLayerConfig],
        ambientMasterGain: Double,
        outputGain: Double
    ) {
        activeSnapshot.stimulus = stimulus
        activeSnapshot.ambientMasterGain = ambientMasterGain
        activeSnapshot.outputGain = outputGain
        activeSnapshot.ambientSlots = buildAmbientSlots(from: ambientLayers)
        if playbackState == .playing {
            activeSnapshot.envelopeRampSeconds = 0.05
        }
        pushSnapshot()
    }

    public func start(
        stimulus: StimulusParameters,
        ambientLayers: [AmbientLayerConfig],
        ambientMasterGain: Double,
        outputGain: Double
    ) {
        pendingPauseWorkItem?.cancel()
        pendingPauseWorkItem = nil
        lastEngineError = nil
        renderer.resetPhasesAndClipFlag()
        telemetry.clippingDetected = false

        activeSnapshot.stimulus = stimulus
        activeSnapshot.ambientMasterGain = ambientMasterGain
        activeSnapshot.outputGain = outputGain
        activeSnapshot.ambientSlots = buildAmbientSlots(from: ambientLayers)
        activeSnapshot.isPlaying = true
        activeSnapshot.targetEnvelopeGain = 1.0
        activeSnapshot.envelopeRampSeconds = max(0.02, stimulus.envelope.fadeInSeconds)
        pushSnapshot()

        ensureEngineRunning()
        playbackState = .playing
        updateTelemetryTimerState()
    }

    public func pause() {
        guard playbackState == .playing else { return }
        activeSnapshot.isPlaying = false
        activeSnapshot.targetEnvelopeGain = 0.0
        activeSnapshot.envelopeRampSeconds = 0.08
        pushSnapshot()
        playbackState = .paused
        updateTelemetryTimerState()
        scheduleEnginePause(after: 0.12)
    }

    public func resume() {
        guard playbackState == .paused else { return }
        pendingPauseWorkItem?.cancel()
        pendingPauseWorkItem = nil
        activeSnapshot.isPlaying = true
        activeSnapshot.targetEnvelopeGain = 1.0
        activeSnapshot.envelopeRampSeconds = 0.12
        pushSnapshot()
        ensureEngineRunning()
        playbackState = .playing
        updateTelemetryTimerState()
    }

    public func stop(fadeOutSeconds: Double? = nil) {
        let fade = max(0.02, fadeOutSeconds ?? activeSnapshot.stimulus.envelope.fadeOutSeconds)
        activeSnapshot.isPlaying = false
        activeSnapshot.targetEnvelopeGain = 0.0
        activeSnapshot.envelopeRampSeconds = fade
        pushSnapshot()
        playbackState = .stopped
        updateTelemetryTimerState()
        scheduleEnginePause(after: fade + 0.08)
    }

    /// Immediate click-free emergency stop.
    public func emergencyStop() {
        renderer.triggerEmergencyStop()
        activeSnapshot.isPlaying = false
        activeSnapshot.targetEnvelopeGain = 0.0
        playbackState = .stopped
        updateTelemetryTimerState()
        scheduleEnginePause(after: 0.05)
    }

    /// Decodes a user-imported audio file off the audio thread into a pre-allocated stereo buffer.
    public func preloadAudioFile(id: UUID, url: URL, completion: @escaping (Result<PreloadedAudioBuffer, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let file = try AVAudioFile(forReading: url)
                let format = file.processingFormat
                let frameCount = AVAudioFrameCount(file.length)
                guard frameCount > 0,
                      let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
                    throw NSError(domain: "WaystationAudio", code: 201, userInfo: [NSLocalizedDescriptionKey: "Empty or unreadable audio file."])
                }
                try file.read(into: pcm)
                let count = Int(pcm.frameLength)
                var left = [Float](repeating: 0, count: count)
                var right = [Float](repeating: 0, count: count)
                if let chData = pcm.floatChannelData {
                    let ch0 = chData[0]
                    let ch1 = format.channelCount > 1 ? chData[1] : chData[0]
                    for i in 0..<count {
                        left[i] = ch0[i]
                        right[i] = ch1[i]
                    }
                }
                let buffer = PreloadedAudioBuffer(id: id, leftSamples: left, rightSamples: right, sampleRate: format.sampleRate)
                DispatchQueue.main.async {
                    self.preloadedBuffers[id] = buffer
                    completion(.success(buffer))
                }
            } catch {
                DispatchQueue.main.async {
                    completion(.failure(error))
                }
            }
        }
    }

    // MARK: - Private Graph & Telemetry

    private func scheduleEnginePause(after delay: TimeInterval) {
        pendingPauseWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self, self.playbackState != .playing else { return }
            self.engine.pause()
        }
        pendingPauseWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    private func pushSnapshot() {
        snapshotGeneration &+= 1
        activeSnapshot.generation = snapshotGeneration
        renderer.applySnapshot(activeSnapshot)
    }

    private func ensureEngineRunning() {
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                lastEngineError = "Audio engine start failed: \(error.localizedDescription)"
            }
        }
    }

    private func handleRouteOrConfigChange() {
        let wasPlaying = (playbackState == .playing)
        rebuildAudioGraph()
        if wasPlaying {
            ensureEngineRunning()
        }
    }

    private func rebuildAudioGraph() {
        let wasRunning = engine.isRunning
        if wasRunning {
            engine.stop()
        }
        if let existing = sourceNode {
            engine.detach(existing)
            sourceNode = nil
        }

        if let uid = preferredDeviceUID, let devID = deviceManager.deviceID(forUID: uid),
           let audioUnit = engine.outputNode.audioUnit {
            var mutableID = devID
            AudioUnitSetProperty(
                audioUnit,
                kAudioOutputUnitProperty_CurrentDevice,
                kAudioUnitScope_Global,
                0,
                &mutableID,
                UInt32(MemoryLayout<AudioDeviceID>.size)
            )
            currentDeviceName = deviceManager.outputDevices.first(where: { $0.uid == uid })?.name ?? "Selected Device"
        } else {
            let defID = deviceManager.getDefaultOutputDeviceID()
            currentDeviceName = deviceManager.outputDevices.first(where: { $0.deviceID == defID })?.name ?? "System Default"
        }

        let outputFormat = engine.outputNode.outputFormat(forBus: 0)
        let nativeSR = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 48000.0
        currentSampleRate = nativeSR
        renderer.updateSampleRate(nativeSR)

        guard let stereoFormat = AVAudioFormat(standardFormatWithSampleRate: nativeSR, channels: 2) else {
            lastEngineError = "Unable to construct stereo format at \(nativeSR) Hz."
            return
        }

        let dsp = self.renderer
        let node = AVAudioSourceNode(format: stereoFormat) { _, _, frameCount, audioBufferList -> OSStatus in
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            guard abl.count >= 2,
                  let leftPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                  let rightPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                for buf in abl {
                    if let ptr = buf.mData {
                        memset(ptr, 0, Int(buf.mDataByteSize))
                    }
                }
                return noErr
            }
            dsp.render(frameCount: frames, leftOut: leftPtr, rightOut: rightPtr)
            return noErr
        }

        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: stereoFormat)
        engine.prepare()

        if wasRunning {
            ensureEngineRunning()
        }
    }

    private func updateTelemetryTimerState() {
        let shouldRun = (playbackState == .playing) && isTelemetryVisible
        if shouldRun {
            if telemetryTimer == nil {
                startTelemetryTimer()
            }
        } else {
            stopTelemetryTimer()
            if playbackState != .playing {
                telemetry.reset()
            }
        }
    }

    private func startTelemetryTimer() {
        let timer = DispatchSource.makeTimerSource(queue: telemetryQueue)
        // 15 Hz is sufficient for visual meters/scopes and halves FFT + SwiftUI publication work.\n        timer.schedule(deadline: .now(), repeating: .milliseconds(67), leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            self?.pollTelemetryOffMain()
        }
        telemetryTimer = timer
        timer.resume()
    }

    private func stopTelemetryTimer() {
        telemetryTimer?.cancel()
        telemetryTimer = nil
    }

    private func pollTelemetryOffMain() {
        let pL = renderer.lastPeakLeft
        let pR = renderer.lastPeakRight
        let rL = renderer.lastRMSLeft
        let rR = renderer.lastRMSRight
        let clip = renderer.clippingDetected

        let readCount = renderer.analysisRingBuffer.readLatest(
            intoLeft: &ringLeftScratch,
            intoRight: &ringRightScratch,
            maxFrames: 1024
        )
        guard readCount > 0 else { return }

        let scopeCount = 256
        let step = max(1, readCount / scopeCount)
        for i in 0..<scopeCount {
            let idx = min(readCount - 1, i * step)
            wfLeftScratch[i] = ringLeftScratch[idx]
            wfRightScratch[i] = ringRightScratch[idx]
        }

        var hasSpectrum = false
        if readCount >= spectrumAnalyzer.fftSize {
            let fullSpec = spectrumAnalyzer.computeSpectrum(samples: Array(ringLeftScratch[0..<readCount]))
            let displayBins = 128
            let usefulBins = min(fullSpec.count, 256)
            for b in 0..<displayBins {
                let idx = min(usefulBins - 1, (b * usefulBins) / displayBins)
                groupedSpectrumScratch[b] = fullSpec[idx]
            }
            hasSpectrum = true
        }

        let wfL = wfLeftScratch
        let wfR = wfRightScratch
        let spec = groupedSpectrumScratch

        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.isTelemetryVisible, self.playbackState == .playing else { return }
            let t = self.telemetry
            t.peakLeft = pL
            t.peakRight = pR
            t.rmsLeft = rL
            t.rmsRight = rR
            t.clippingDetected = clip
            t.waveformLeft = wfL
            t.waveformRight = wfR
            if hasSpectrum {
                t.spectrumMagnitudes = spec
            }
        }
    }

    private func buildAmbientSlots(from layers: [AmbientLayerConfig]) -> (
        RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot,
        RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot, RenderAmbientSlot
    ) {
        var slots = Array(repeating: RenderAmbientSlot(), count: 8)
        for (i, layer) in layers.prefix(8).enumerated() {
            let slotType: RenderAmbientSlotType
            switch layer.kind {
            case .noiseBed(let color):
                slotType = .noiseBed(color)
            case .synthesizedDrone(let baseHz, let detuneCents):
                slotType = .synthesizedDrone(baseHz: baseHz, detuneCents: detuneCents)
            case .audioFile(let id, _, let path):
                if let buf = preloadedBuffers[id] {
                    slotType = .audioFile(buf)
                } else {
                    let url = URL(fileURLWithPath: path)
                    if FileManager.default.fileExists(atPath: path) {
                        preloadAudioFile(id: id, url: url) { _ in }
                    }
                    slotType = .empty
                }
            }
            slots[i] = RenderAmbientSlot(type: slotType, gain: layer.gain, isEnabled: layer.isEnabled)
        }
        return (slots[0], slots[1], slots[2], slots[3], slots[4], slots[5], slots[6], slots[7])
    }
}

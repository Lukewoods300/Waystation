import Foundation

/// Leaf ObservableObject for 1 Hz session clock display so parameter sliders
/// in ObservatoryView are never invalidated by timer ticks.
public final class PlaybackClockStore: ObservableObject {
    @Published public var elapsedSeconds: Double = 0.0
    @Published public var totalDurationSeconds: Double = 900.0

    public init() {}

    public var progress: Double {
        guard totalDurationSeconds > 0 else { return 0 }
        return min(1.0, max(0.0, elapsedSeconds / totalDurationSeconds))
    }

    public var remainingSeconds: Double {
        max(0.0, totalDurationSeconds - elapsedSeconds)
    }
}

/// High-level playback conductor coordinating single-stimulus Observatory sessions
/// and multi-stage Library presets/compositions.
public final class SessionConductor: ObservableObject {
    @Published public var liveStimulus: StimulusParameters
    @Published public var liveAmbientLayers: [AmbientLayerConfig] = []
    @Published public var liveAmbientGain: Double = 0.25
    @Published public var outputGain: Double
    @Published public var quickDurationSeconds: Double = 900.0 // 15 minutes default

    @Published public private(set) var activeComposition: SessionComposition?
    @Published public private(set) var currentStageIndex: Int = 0

    public let clock = PlaybackClockStore()
    public let engine: AudioEngineService
    public let store: PersistenceStore

    private var schedulerTimer: Timer?
    private var elapsedInternal: Double = 0.0
    private var totalInternal: Double = 900.0
    private var lastPublishedSecond: Int = -1
    private var stageElapsedSeconds: Double = 0.0
    private var lastTickDate: Date?

    public init(engine: AudioEngineService, store: PersistenceStore) {
        self.engine = engine
        self.store = store
        self.liveStimulus = StimulusParameters()
        self.outputGain = store.settings.defaultOutputGain
    }

    public var progress: Double {
        guard totalInternal > 0 else { return 0 }
        return min(1.0, max(0.0, elapsedInternal / totalInternal))
    }

    public var elapsedSeconds: Double { elapsedInternal }
    public var remainingSeconds: Double { max(0.0, totalInternal - elapsedInternal) }

    public var currentStageName: String {
        if let comp = activeComposition, comp.stages.indices.contains(currentStageIndex) {
            return comp.stages[currentStageIndex].name
        }
        return liveStimulus.kind.displayName
    }

    /// Switches the conductor back to direct single-stage editing.
    /// Call only when playback is stopped so an active composition is never interrupted.
    public func prepareLiveEditing() {
        guard engine.playbackState == .stopped else { return }
        activeComposition = nil
        currentStageIndex = 0
    }

    /// Starts a direct Observatory session with the current `liveStimulus` and `liveAmbientLayers`.
    public func startLiveObservatorySession() {
        activeComposition = nil
        currentStageIndex = 0
        elapsedInternal = 0.0
        stageElapsedSeconds = 0.0
        totalInternal = max(5.0, quickDurationSeconds)
        lastPublishedSecond = 0
        clock.elapsedSeconds = 0.0
        clock.totalDurationSeconds = totalInternal

        engine.start(
            stimulus: liveStimulus,
            ambientLayers: liveAmbientLayers,
            ambientMasterGain: liveAmbientGain,
            outputGain: outputGain
        )
        startTimer()
    }

    /// Starts a multi-stage SessionComposition (e.g., from Library or imported JSON).
    public func startComposition(_ composition: SessionComposition) {
        guard !composition.stages.isEmpty else { return }
        activeComposition = composition
        currentStageIndex = 0
        elapsedInternal = 0.0
        stageElapsedSeconds = 0.0
        totalInternal = max(1.0, composition.totalDurationSeconds)
        lastPublishedSecond = 0
        clock.elapsedSeconds = 0.0
        clock.totalDurationSeconds = totalInternal

        let first = composition.stages[0]
        liveStimulus = first.stimulus
        liveAmbientLayers = first.ambientLayers
        liveAmbientGain = first.ambientGain

        engine.start(
            stimulus: first.stimulus,
            ambientLayers: first.ambientLayers,
            ambientMasterGain: first.ambientGain,
            outputGain: outputGain
        )
        startTimer()
    }

    public func pause() {
        schedulerTimer?.invalidate()
        schedulerTimer = nil
        engine.pause()
    }

    public func resume() {
        guard engine.playbackState == .paused else { return }
        engine.resume()
        startTimer()
    }

    public func stop() {
        schedulerTimer?.invalidate()
        schedulerTimer = nil
        engine.stop()
    }

    public func emergencyStop() {
        schedulerTimer?.invalidate()
        schedulerTimer = nil
        engine.emergencyStop()
    }

    /// Pushes live Observatory edits to the running engine immediately.
    public func syncLiveParameters() {
        if engine.playbackState == .playing {
            engine.updateParameters(
                stimulus: liveStimulus,
                ambientLayers: liveAmbientLayers,
                ambientMasterGain: liveAmbientGain,
                outputGain: outputGain
            )
        }
    }

    // MARK: - Internal Scheduler

    private func startTimer() {
        schedulerTimer?.invalidate()
        lastTickDate = Date()
        // 4 Hz is plenty for stage/ramp scheduling; clock UI updates at 1 Hz only when whole second changes.
        let timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer.tolerance = 0.05
        schedulerTimer = timer
    }

    private func tick() {
        let now = Date()
        let dt = now.timeIntervalSince(lastTickDate ?? now)
        lastTickDate = now
        guard dt > 0, engine.playbackState == .playing else { return }

        elapsedInternal += dt
        stageElapsedSeconds += dt

        let wholeSec = Int(elapsedInternal)
        if wholeSec != lastPublishedSecond {
            lastPublishedSecond = wholeSec
            clock.elapsedSeconds = elapsedInternal
        }

        if let comp = activeComposition {
            advanceComposition(comp)
        } else if elapsedInternal >= totalInternal {
            stop()
        }
    }

    private func advanceComposition(_ comp: SessionComposition) {
        guard comp.stages.indices.contains(currentStageIndex) else {
            stop()
            return
        }
        let stage = comp.stages[currentStageIndex]

        // Apply optional stage frequency ramp
        if let ramp = stage.frequencyRamp, ramp.isEnabled {
            let t = min(1.0, max(0.0, stageElapsedSeconds / max(1.0, stage.durationSeconds)))
            var ramped = stage.stimulus
            ramped.binauralInputMode = .carrierAndBeat
            ramped.carrierHz = stage.stimulus.carrierHz + (ramp.targetCarrierHz - stage.stimulus.carrierHz) * t
            ramped.beatHz = stage.stimulus.beatHz + (ramp.targetBeatHz - stage.stimulus.beatHz) * t
            liveStimulus = ramped
            engine.updateParameters(
                stimulus: ramped,
                ambientLayers: stage.ambientLayers,
                ambientMasterGain: stage.ambientGain,
                outputGain: outputGain
            )
        }

        if stageElapsedSeconds >= stage.durationSeconds {
            let nextIndex = currentStageIndex + 1
            if comp.stages.indices.contains(nextIndex) {
                currentStageIndex = nextIndex
                stageElapsedSeconds = 0.0
                let nextStage = comp.stages[nextIndex]
                liveStimulus = nextStage.stimulus
                liveAmbientLayers = nextStage.ambientLayers
                liveAmbientGain = nextStage.ambientGain
                engine.updateParameters(
                    stimulus: nextStage.stimulus,
                    ambientLayers: nextStage.ambientLayers,
                    ambientMasterGain: nextStage.ambientGain,
                    outputGain: outputGain
                )
            } else {
                stop()
            }
        }
    }
}

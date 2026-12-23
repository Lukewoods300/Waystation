import SwiftUI
import AppKit
import UniformTypeIdentifiers
import WaystationAudioCore

public struct ObservatoryView: View {
    @ObservedObject var conductor: SessionConductor
    @ObservedObject var engine: AudioEngineService
    @ObservedObject var store: PersistenceStore
    @Binding var showAdvancedControls: Bool
    @Binding var showTechnicalPanel: Bool

    @State private var isWindowVisible: Bool = true
    @State private var isApplicationVisible: Bool = true

    public init(
        conductor: SessionConductor,
        engine: AudioEngineService,
        store: PersistenceStore,
        showAdvancedControls: Binding<Bool>,
        showTechnicalPanel: Binding<Bool>
    ) {
        self.conductor = conductor
        self.engine = engine
        self.store = store
        self._showAdvancedControls = showAdvancedControls
        self._showTechnicalPanel = showTechnicalPanel
    }

    private var isPlaying: Bool { engine.playbackState == .playing }
    private var isPaused: Bool { engine.playbackState == .paused }
    private var stim: StimulusParameters { conductor.liveStimulus }

    public var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                // Top Header Bar
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("STUDIO / CONTROL DECK")
                            .font(DORFicTheme.label(11))
                            .tracking(2.0)
                            .foregroundColor(.white)
                        Text(conductor.currentStageName)
                            .font(DORFicTheme.display(21))
                            .foregroundColor(.white)
                    }

                    Spacer()

                    HStack(spacing: 10) {
                        Toggle(isOn: $showAdvancedControls) {
                            Text("Controls")
                                .font(.system(size: 11.5))
                        }
                        .toggleStyle(.button)
                        .tint(DORFicTheme.mutedMoss)

                        Toggle(isOn: $showTechnicalPanel) {
                            Text("Telemetry")
                                .font(.system(size: 11.5))
                        }
                        .toggleStyle(.button)
                        .tint(DORFicTheme.agedBronze)

                        Button(action: { conductor.emergencyStop() }) {
                            Label("Emergency Stop", systemImage: "stop.circle.fill")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(DORFicTheme.cinnabar)
                        .help("Immediate click-free fade to silence (⌘.)")
                    }
                }
                .padding(12)
                .background(
                    // Static layers only: gradient, tiled grit, one fixed-size splatter canvas.
                    ZStack {
                        DORFicTheme.shellGradient
                        DORFicWeathering(opacity: 0.85)
                        DORFicSplatter(
                            seed: 21,
                            canvasSize: CGSize(width: 380, height: 110),
                            palette: [DORFicTheme.ink, DORFicTheme.rust, Color.white],
                            origin: UnitPoint(x: 0.35, y: 0.45)
                        )
                    }
                )
                .clipShape(DORFicRoughRect(seed: 4, jitter: 3.2, pitch: 24))
                .overlay(alignment: .bottomLeading) {
                    // The one off-grid element on this screen: a label that bleeds past the header.
                    DORFicSticker(lines: ["UNIT 07", "BATCH 0471 / HAND ASSEMBLED"], tilt: -3.5)
                        .offset(x: 190, y: 10)
                }
                .foregroundColor(.white)

                // Central Living Field & Readout
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(colors: [DORFicTheme.obsidian, Color(red: 0.13, green: 0.14, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(DORFicTheme.shellOrange.opacity(isPlaying ? 0.72 : 0.42), lineWidth: 1.25)
                        )

                    OrganicFieldCanvas(
                        stimulus: stim,
                        rmsProvider: { engine.latestRMSLevel },
                        activeLayerCount: conductor.liveAmbientLayers.filter(\.isEnabled).count,
                        progress: conductor.progress,
                        isPlaying: isPlaying,
                        reduceMotionOverride: store.settings.reduceMotionOverride
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        DORFicRegistrationFrame()
                            .stroke(Color.white.opacity(0.46), lineWidth: 0.75)
                            .padding(9)
                            .allowsHitTesting(false)
                    }

                    // Static white registration frame; no timer, animation, or Canvas redraw.
                    VStack {
                        HStack {
                            hudMark("FIELD / 01")
                            Spacer()
                            hudMark("WS—AUDIO")
                        }
                        Spacer()
                        HStack {
                            hudMark("SIGNAL GEOMETRY")
                            Spacer()
                            hudMark("VENTURA / 13.x")
                            HStack(spacing: 3) {
                                ForEach(0..<6, id: \.self) { _ in
                                    Capsule()
                                        .fill(isPlaying ? DORFicTheme.contamCyan : Color.white.opacity(0.58))
                                        .frame(width: 7, height: 2)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .allowsHitTesting(false)

                    // Central Readout Overlay
                    VStack(spacing: 10) {
                        Text(engine.playbackState.rawValue.uppercased())
                            .font(.system(size: 9.5, weight: .semibold))
                            .tracking(2.2)
                            .foregroundColor(isPlaying ? DORFicTheme.contamCyan : (isPaused ? DORFicTheme.signalOrange : DORFicTheme.wellText.opacity(0.62)))

                        SessionTimerReadoutView(clock: conductor.clock)

                        if stim.kind == .binaural || stim.kind == .monaural {
                            HStack(spacing: 22) {
                                readoutPill("LEFT", DORFicTheme.formatHz(stim.resolvedLeftHz))
                                readoutPill("BEAT", DORFicTheme.formatHz(stim.resolvedBeatHz), accent: true)
                                readoutPill("RIGHT", DORFicTheme.formatHz(stim.resolvedRightHz))
                            }
                        } else if stim.kind == .pureTone || stim.kind == .amplitudeModulated || stim.kind == .isochronic {
                            HStack(spacing: 22) {
                                readoutPill("CARRIER", DORFicTheme.formatHz(stim.resolvedCarrierHz), accent: true)
                                if stim.resolvedBeatHz > 0 {
                                    readoutPill("RATE", DORFicTheme.formatHz(stim.resolvedBeatHz))
                                }
                                readoutPill("WAVE", stim.waveform.displayName)
                            }
                        } else if stim.kind == .frequencySweep {
                            HStack(spacing: 22) {
                                readoutPill("START", DORFicTheme.formatHz(stim.sweepStartHz))
                                readoutPill("END", DORFicTheme.formatHz(stim.sweepEndHz), accent: true)
                            }
                        } else if stim.kind == .noise {
                            readoutPill("SPECTRUM", stim.noiseColor.displayName, accent: true)
                        } else {
                            readoutPill("CONDITION", "Silence Baseline")
                        }

                        // Transport Controls
                        HStack(spacing: 12) {
                            if engine.playbackState == .stopped {
                                Button(action: { conductor.startLiveObservatorySession() }) {
                                    Label("Begin Listening", systemImage: "play.fill")
                                        .font(.system(size: 13, weight: .medium))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 6)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DORFicTheme.agedBronze)
                            } else if isPlaying {
                                Button(action: { conductor.pause() }) {
                                    Label("Pause", systemImage: "pause.fill")
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.bordered)
                                .tint(DORFicTheme.paleGold)

                                Button(action: {
                                    conductor.stop()
                                }) {
                                    Label("End Session", systemImage: "stop.fill")
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.bordered)
                                .tint(DORFicTheme.mutedMoss)
                            } else if isPaused {
                                Button(action: { conductor.resume() }) {
                                    Label("Resume", systemImage: "play.fill")
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(DORFicTheme.agedBronze)

                                Button(action: {
                                    conductor.stop()
                                }) {
                                    Label("End Session", systemImage: "stop.fill")
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                }
                                .buttonStyle(.bordered)
                                .tint(DORFicTheme.mutedMoss)
                            }
                        }
                        .padding(.top, 6)
                    }
                    .padding(24)
                }
                .frame(height: 330)

                // Gain & Quick Bar (recedes slightly during playback for calm focus)
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("OUTPUT GAIN")
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.3)
                                .foregroundColor(DORFicTheme.shellOrange)
                            Spacer()
                            Text(String(format: "%.0f%%", conductor.outputGain * 100))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(DORFicTheme.parchment)
                        }
                        Slider(value: Binding(
                            get: { conductor.outputGain },
                            set: { newVal in
                                conductor.outputGain = newVal
                                conductor.syncLiveParameters()
                            }
                        ), in: 0.0...1.0)
                        .tint(DORFicTheme.warmAmber)

                        Text("Waystation Audio cannot measure your actual headphone SPL. Start at a conservative level.")
                            .font(.system(size: 10.5))
                            .foregroundColor(DORFicTheme.ash)
                    }
                    .frame(maxWidth: .infinity)

                    Divider().frame(height: 44).background(DORFicTheme.mutedMoss.opacity(0.3))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("SESSION DURATION")
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.3)
                                .foregroundColor(DORFicTheme.paleGold.opacity(0.85))
                            Spacer()
                            Text(DORFicTheme.formatDuration(conductor.quickDurationSeconds))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(DORFicTheme.parchment)
                        }
                        // Quantized binding instead of `step: 60` (see Binding.quantized): 59 NSSlider tick marks avoided.
                        Slider(value: $conductor.quickDurationSeconds.quantized(in: 60...3600, step: 60), in: 60...3600)
                            .tint(DORFicTheme.mutedMoss)
                            .disabled(engine.playbackState != .stopped)
                        .help("Duration can be changed when no session is active.")
                        SessionElapsedTextView(clock: conductor.clock)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(14)
                .dorficSurface(cornerRadius: 12)
                .opacity(isPlaying ? 0.72 : 1.0)

                // Validation Warnings
                if !stim.validationWarnings.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(stim.validationWarnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.triangle")
                                .font(.system(size: 11.5))
                                .foregroundColor(DORFicTheme.paleGold)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .dorficSurface(cornerRadius: 10, highlight: true)
                }

                // Expandable Instrument Parameters & Ambient Layers
                if showAdvancedControls {
                    HStack(alignment: .top, spacing: 14) {
                        stimulusControlsCard
                        ambientLayersCard
                    }
                    .opacity(isPlaying ? 0.78 : 1.0)
                }

                // Optional Technical Signal Panel
                if showTechnicalPanel {
                    TechnicalPanelView(engine: engine, stimulus: stim)
                }
            }
            .padding(22)
        }
        .background(DORFicPageBackground(variant: .studio))
        .onAppear {
            isApplicationVisible = !NSApp.isHidden
            refreshWindowVisibility()
            updateTelemetryVisibility()
        }
        .onDisappear {
            engine.setTelemetryVisible(false)
        }
        .onChange(of: showTechnicalPanel) { _ in
            updateTelemetryVisibility()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            updateWindowVisibility(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { note in
            if note.object is NSWindow {
                isWindowVisible = false
                updateTelemetryVisibility()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { note in
            updateWindowVisibility(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in
            isApplicationVisible = false
            updateTelemetryVisibility()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didUnhideNotification)) { _ in
            isApplicationVisible = true
            refreshWindowVisibility()
            updateTelemetryVisibility()
        }
    }

    private func updateTelemetryVisibility() {
        engine.setTelemetryVisible(
            showTechnicalPanel && isWindowVisible && isApplicationVisible
        )
    }

    private func refreshWindowVisibility() {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            isWindowVisible = window.occlusionState.contains(.visible) && !window.isMiniaturized
        }
    }

    private func updateWindowVisibility(from notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        isWindowVisible = window.occlusionState.contains(.visible) && !window.isMiniaturized
        updateTelemetryVisibility()
    }

    private func hudMark(_ value: String) -> some View {
        Text(value)
            .font(DORFicTheme.label(8))
            .tracking(1.1)
            .foregroundColor(.white.opacity(0.76))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .overlay(Rectangle().stroke(Color.white.opacity(0.42), lineWidth: 0.6))
    }

    private func readoutPill(_ label: String, _ value: String, accent: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .tracking(1.3)
                .foregroundColor(DORFicTheme.wellText.opacity(0.58))
            Text(value)
                .font(DORFicTheme.readout(13.5))
                .foregroundColor(accent ? DORFicTheme.orangeHighlight : DORFicTheme.wellText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(DORFicTheme.obsidian.opacity(0.96))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private var stimulusControlsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            DORFicSectionLabel("Stimulus Configuration", subtitle: stim.kind.scientificDistinction)

            Picker("Stimulus Type", selection: Binding(
                get: { conductor.liveStimulus.kind },
                set: { newKind in
                    conductor.liveStimulus.kind = newKind
                    conductor.syncLiveParameters()
                }
            )) {
                ForEach(StimulusKind.allCases) { kind in
                    Text(kind.displayName).tag(kind)
                }
            }
            .pickerStyle(.menu)

            if stim.kind == .binaural || stim.kind == .monaural {
                Picker("Input Mode", selection: Binding(
                    get: { conductor.liveStimulus.binauralInputMode },
                    set: { mode in
                        conductor.liveStimulus.binauralInputMode = mode
                        conductor.syncLiveParameters()
                    }
                )) {
                    ForEach(BinauralInputMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if stim.binauralInputMode == .carrierAndBeat {
                    parameterSlider("Carrier Frequency", value: Binding(
                        get: { conductor.liveStimulus.carrierHz },
                        set: { conductor.liveStimulus.carrierHz = $0; conductor.syncLiveParameters() }
                    ), range: 60...1200, unit: "Hz")

                    parameterSlider("Beat Frequency", value: Binding(
                        get: { conductor.liveStimulus.beatHz },
                        set: { conductor.liveStimulus.beatHz = $0; conductor.syncLiveParameters() }
                    ), range: 0.5...50, step: 0.5, unit: "Hz")
                } else {
                    parameterSlider("Left Channel", value: Binding(
                        get: { conductor.liveStimulus.leftHz },
                        set: { conductor.liveStimulus.leftHz = $0; conductor.syncLiveParameters() }
                    ), range: 60...1200, unit: "Hz")

                    parameterSlider("Right Channel", value: Binding(
                        get: { conductor.liveStimulus.rightHz },
                        set: { conductor.liveStimulus.rightHz = $0; conductor.syncLiveParameters() }
                    ), range: 60...1200, unit: "Hz")
                }
            } else if stim.kind == .pureTone || stim.kind == .amplitudeModulated || stim.kind == .isochronic {
                Picker("Waveform", selection: Binding(
                    get: { conductor.liveStimulus.waveform },
                    set: { conductor.liveStimulus.waveform = $0; conductor.syncLiveParameters() }
                )) {
                    ForEach(PureWaveform.allCases) { wf in
                        Text(wf.displayName).tag(wf)
                    }
                }
                .pickerStyle(.segmented)

                Text(stim.waveform.harmonicTradeoffNote)
                    .font(.system(size: 10.5))
                    .foregroundColor(DORFicTheme.ash)

                parameterSlider("Frequency", value: Binding(
                    get: { conductor.liveStimulus.carrierHz },
                    set: { conductor.liveStimulus.carrierHz = $0; conductor.syncLiveParameters() }
                ), range: 40...2000, unit: "Hz")

                if stim.kind == .amplitudeModulated || stim.kind == .isochronic {
                    parameterSlider("Modulation / Pulse Rate", value: Binding(
                        get: { conductor.liveStimulus.beatHz },
                        set: { conductor.liveStimulus.beatHz = $0; conductor.syncLiveParameters() }
                    ), range: 0.5...40, step: 0.5, unit: "Hz")
                }
            } else if stim.kind == .noise {
                Picker("Noise Color", selection: Binding(
                    get: { conductor.liveStimulus.noiseColor },
                    set: { conductor.liveStimulus.noiseColor = $0; conductor.syncLiveParameters() }
                )) {
                    ForEach(NoiseColor.allCases) { color in
                        Text(color.displayName).tag(color)
                    }
                }
                .pickerStyle(.segmented)
                Text(stim.noiseColor.spectralDescription)
                    .font(.system(size: 10.5))
                    .foregroundColor(DORFicTheme.ash)
            } else if stim.kind == .frequencySweep {
                parameterSlider("Sweep Start", value: Binding(
                    get: { conductor.liveStimulus.sweepStartHz },
                    set: { conductor.liveStimulus.sweepStartHz = $0; conductor.syncLiveParameters() }
                ), range: 50...1500, unit: "Hz")
                parameterSlider("Sweep End", value: Binding(
                    get: { conductor.liveStimulus.sweepEndHz },
                    set: { conductor.liveStimulus.sweepEndHz = $0; conductor.syncLiveParameters() }
                ), range: 50...1500, unit: "Hz")
            }

            Divider().background(DORFicTheme.mutedMoss.opacity(0.25))

            parameterSlider("Stimulus Gain", value: Binding(
                get: { conductor.liveStimulus.stimulusGain },
                set: { conductor.liveStimulus.stimulusGain = $0; conductor.syncLiveParameters() }
            ), range: 0...1, step: 0.01, unit: "")

            parameterSlider("Channel Balance (L/R)", value: Binding(
                get: { conductor.liveStimulus.channelBalance },
                set: { conductor.liveStimulus.channelBalance = $0; conductor.syncLiveParameters() }
            ), range: -1...1, step: 0.05, unit: "")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dorficSurface(cornerRadius: 14)
    }

    private var ambientLayersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                DORFicSectionLabel("Ambient Layers", subtitle: "Independent soundscape beds (do not alter core stimulus accuracy)")
                Spacer()
                Menu("Add Layer") {
                    Button("Pink Noise Bed") { addAmbient(.noiseBed(.pink)) }
                    Button("Brownian Noise Bed") { addAmbient(.noiseBed(.brownian)) }
                    Button("White Noise Bed") { addAmbient(.noiseBed(.white)) }
                    Button("Harmonic Drone (110 Hz)") { addAmbient(.synthesizedDrone(baseHz: 110.0, detuneCents: 4.0)) }
                    Divider()
                    Button("Import Audio File...") { importAmbientAudioFile() }
                }
                .menuStyle(.borderedButton)
                .controlSize(.small)
            }

            parameterSlider("Ambient Master Gain", value: Binding(
                get: { conductor.liveAmbientGain },
                set: { conductor.liveAmbientGain = $0; conductor.syncLiveParameters() }
            ), range: 0...1, step: 0.01, unit: "")

            if conductor.liveAmbientLayers.isEmpty {
                Text("No active ambient layers. Add a noise bed, synthesized drone, or local audio recording.")
                    .font(.system(size: 11.5))
                    .foregroundColor(DORFicTheme.ash)
                    .padding(.vertical, 12)
            } else {
                ForEach($conductor.liveAmbientLayers) { $layer in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { layer.isEnabled },
                            set: { layer.isEnabled = $0; conductor.syncLiveParameters() }
                        ))
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 2) {
                            Text(layer.kind.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(DORFicTheme.parchment)
                            Slider(value: Binding(
                                get: { layer.gain },
                                set: { layer.gain = $0; conductor.syncLiveParameters() }
                            ), in: 0...1)
                            .tint(DORFicTheme.mutedMoss)
                        }

                        Button(action: {
                            conductor.liveAmbientLayers.removeAll { $0.id == layer.id }
                            conductor.syncLiveParameters()
                        }) {
                            Image(systemName: "xmark.circle")
                                .foregroundColor(DORFicTheme.ash)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(8)
                    .background(DORFicTheme.obsidian.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .dorficSurface(cornerRadius: 14)
    }

    private func parameterSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double = 1.0,
        unit: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundColor(DORFicTheme.lichen)
                Spacer()
                Text(unit.isEmpty ? String(format: "%.2f", value.wrappedValue) : String(format: "%.1f %@", value.wrappedValue, unit))
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(DORFicTheme.parchment)
            }
            // No `step:` here on purpose. On macOS, Slider(value:in:step:) is backed by an
            // NSSlider with one tick mark per step, so a 60...1200 Hz range at step 1 means
            // ~1,140 tick marks per slider (1,960 for 40...2000 Hz) laid out on every resize
            // frame. Quantizing in the binding keeps stored values on the same grid.
            Slider(value: value.quantized(in: range, step: step), in: range)
                .tint(DORFicTheme.agedBronze)
        }
    }

    private func addAmbient(_ kind: AmbientLayerKind) {
        conductor.liveAmbientLayers.append(AmbientLayerConfig(kind: kind, gain: 0.25, isEnabled: true))
        conductor.syncLiveParameters()
    }

    private func importAmbientAudioFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            let id = UUID()
            engine.preloadAudioFile(id: id, url: url) { result in
                if case .success = result {
                    let layer = AmbientLayerConfig(
                        id: id,
                        kind: .audioFile(id: id, name: url.lastPathComponent, path: url.path),
                        gain: 0.30,
                        isEnabled: true
                    )
                    conductor.liveAmbientLayers.append(layer)
                    conductor.syncLiveParameters()
                }
            }
        }
    }
}

private struct DORFicRegistrationFrame: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let arm: CGFloat = 13
        let inset: CGFloat = 1
        let corners: [(CGPoint, CGFloat, CGFloat)] = [
            (CGPoint(x: rect.minX + inset, y: rect.minY + inset), 1, 1),
            (CGPoint(x: rect.maxX - inset, y: rect.minY + inset), -1, 1),
            (CGPoint(x: rect.minX + inset, y: rect.maxY - inset), 1, -1),
            (CGPoint(x: rect.maxX - inset, y: rect.maxY - inset), -1, -1)
        ]
        for (point, xDirection, yDirection) in corners {
            path.move(to: point)
            path.addLine(to: CGPoint(x: point.x + CGFloat(xDirection) * arm, y: point.y))
            path.move(to: point)
            path.addLine(to: CGPoint(x: point.x, y: point.y + CGFloat(yDirection) * arm))
        }
        for tick in stride(from: CGFloat(0), through: rect.width, by: 32) {
            let x = rect.minX + tick
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.minY + 3))
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY - 3))
        }
        return path
    }
}

private struct SessionTimerReadoutView: View {
    @ObservedObject var clock: PlaybackClockStore

    var body: some View {
        Text(DORFicTheme.formatDuration(clock.remainingSeconds))
            .font(DORFicTheme.readout(38))
            .foregroundColor(DORFicTheme.wellText)
    }
}

private struct SessionElapsedTextView: View {
    @ObservedObject var clock: PlaybackClockStore

    var body: some View {
        Text("Elapsed: \(DORFicTheme.formatDuration(clock.elapsedSeconds))")
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundColor(DORFicTheme.ash)
    }
}

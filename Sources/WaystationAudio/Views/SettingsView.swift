import SwiftUI
import UniformTypeIdentifiers
import WaystationAudioCore

public struct SettingsView: View {
    @ObservedObject var store: PersistenceStore
    @ObservedObject var engine: AudioEngineService
    @ObservedObject var deviceManager: AudioDeviceManager

    @State private var backupStatus: String?

    public init(store: PersistenceStore, engine: AudioEngineService, deviceManager: AudioDeviceManager) {
        self.store = store
        self.engine = engine
        self.deviceManager = deviceManager
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("SETTINGS")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(2.0)
                        .foregroundColor(DORFicTheme.paleGold.opacity(0.85))
                    Text("Audio Routing, Safety & Local Data")
                        .font(.system(size: 20, weight: .light, design: .serif))
                        .foregroundColor(DORFicTheme.parchment)
                }
                .overlay(alignment: .topLeading) {
                    // The one off-grid element on this screen. Placed beside the title, well clear of controls.
                    DORFicSticker(lines: ["ROUTING", "CHECK LEVEL BEFORE USE"], tilt: 3.5, seed: 29)
                        .offset(x: 350, y: -4)
                }

                // Audio Device & Sample Rate
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        DORFicSectionLabel("Audio Output Device", subtitle: "Uses the native device sample rate without resampling")
                        Spacer()
                        Button("Refresh Devices") {
                            deviceManager.refreshDevices()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Picker("Output Device", selection: Binding(
                        get: { store.settings.preferredDeviceUID ?? "" },
                        set: { newUID in
                            let resolved: String? = newUID.isEmpty ? nil : newUID
                            store.settings.preferredDeviceUID = resolved
                            store.saveSettings()
                            engine.selectOutputDevice(uid: resolved)
                        }
                    )) {
                        Text("System Default").tag("")
                        ForEach(deviceManager.outputDevices) { dev in
                            Text("\(dev.name) (\(Int(dev.sampleRate)) Hz, \(dev.outputChannels) ch)").tag(dev.uid)
                        }
                    }

                    HStack(spacing: 24) {
                        Text("Active Device: \(engine.currentDeviceName)")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(DORFicTheme.lichen)
                        Text("Native Sample Rate: \(Int(engine.currentSampleRate)) Hz")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundColor(DORFicTheme.paleGold)
                    }
                }
                .padding(16)
                .dorficSurface(cornerRadius: 12)

                // Gain & Envelope Defaults
                VStack(alignment: .leading, spacing: 12) {
                    DORFicSectionLabel("Conservative Defaults & Accessibility")

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Default Startup Output Gain")
                                .font(.system(size: 12)).foregroundColor(DORFicTheme.lichen)
                            Spacer()
                            Text(String(format: "%.0f%%", store.settings.defaultOutputGain * 100))
                                .font(.system(size: 12, design: .monospaced)).foregroundColor(DORFicTheme.parchment)
                        }
                        Slider(value: Binding(
                            get: { store.settings.defaultOutputGain },
                            set: { store.settings.defaultOutputGain = $0; store.saveSettings() }
                        ).quantized(in: 0.05...0.75, step: 0.05), in: 0.05...0.75)
                    }

                    Toggle("Reduce Motion in Living Field Visualization", isOn: Binding(
                        get: { store.settings.reduceMotionOverride },
                        set: { store.settings.reduceMotionOverride = $0; store.saveSettings() }
                    ))
                }
                .padding(16)
                .dorficSurface(cornerRadius: 12)

                // Local Data & Backup
                VStack(alignment: .leading, spacing: 12) {
                    DORFicSectionLabel("Local Storage & Backup", subtitle: "Offline-only storage at \(store.baseDirectory.path)")

                    HStack(spacing: 12) {
                        Button("Export Full Backup Archive...") { exportBackup() }
                            .buttonStyle(.bordered)
                        Button("Restore Backup Archive...") { importBackup() }
                            .buttonStyle(.bordered)
                    }

                    if let status = backupStatus {
                        Text(status)
                            .font(.system(size: 11.5))
                            .foregroundColor(DORFicTheme.paleGold)
                    }
                }
                .padding(16)
                .dorficSurface(cornerRadius: 12)

                // Epistemic & Safety Charter
                VStack(alignment: .leading, spacing: 8) {
                    DORFicSectionLabel("Instrument Principles & Limitations")
                    Text("• Waystation Audio generates precise acoustic signals (binaural, monaural, amplitude-modulated, isochronic, noise, and pure tones) using floating-point DSP.\n• The application cannot measure your actual headphone sound-pressure level (dB SPL). Always begin listening at a conservative gain.\n• Binaural beats require stereo headphone separation; monaural beats sum acoustically prior to output.\n• Frequencies are not presented as guaranteed methods for inducing specific neurological or psychological states.")
                        .font(.system(size: 11.5))
                        .foregroundColor(DORFicTheme.lichen)
                        .lineSpacing(4)
                }
                .padding(16)
                .dorficSurface(cornerRadius: 12)
            }
            .padding(22)
        }
        .background(DORFicPageBackground(variant: .settings))
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "waystation_audio_backup.json"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.exportBackupArchive(to: url)
                backupStatus = "Backup exported to \(url.lastPathComponent)."
            } catch {
                backupStatus = "Backup export failed: \(error.localizedDescription)"
            }
        }
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try store.importBackupArchive(from: url)
                backupStatus = "Backup restored from \(url.lastPathComponent)."
            } catch {
                backupStatus = "Backup restore failed: \(error.localizedDescription)"
            }
        }
    }
}

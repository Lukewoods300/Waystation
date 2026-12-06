import SwiftUI
import AppKit
import WaystationAudioCore

final class WaystationAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct WaystationAudioApp: App {
    @NSApplicationDelegateAdaptor(WaystationAppDelegate.self) private var appDelegate

    @StateObject private var store: PersistenceStore
    @StateObject private var deviceManager: AudioDeviceManager
    @StateObject private var engine: AudioEngineService
    @StateObject private var conductor: SessionConductor

    init() {
        let persistence = PersistenceStore()
        let devices = AudioDeviceManager()
        let audioEngine = AudioEngineService(deviceManager: devices)
        if let preferredUID = persistence.settings.preferredDeviceUID {
            audioEngine.selectOutputDevice(uid: preferredUID)
        }
        let sessionConductor = SessionConductor(engine: audioEngine, store: persistence)

        _store = StateObject(wrappedValue: persistence)
        _deviceManager = StateObject(wrappedValue: devices)
        _engine = StateObject(wrappedValue: audioEngine)
        _conductor = StateObject(wrappedValue: sessionConductor)
    }

    var body: some Scene {
        WindowGroup("Waystation Audio") {
            MainWorkspaceView(
                store: store,
                deviceManager: deviceManager,
                engine: engine,
                conductor: conductor
            )
            .frame(minWidth: 1040, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appTermination) {
                Button("Emergency Stop") {
                    conductor.emergencyStop()
                }
                .keyboardShortcut(".", modifiers: [.command])
            }
        }
    }
}

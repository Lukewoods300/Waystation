import SwiftUI
import WaystationAudioCore

public enum WorkspaceTab: String, CaseIterable, Identifiable {
    case observatory
    case library
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .observatory: return "Studio"
        case .library: return "Library"
        case .settings: return "Settings"
        }
    }

    public var iconName: String {
        switch self {
        case .observatory: return "slider.horizontal.3"
        case .library: return "books.vertical"
        case .settings: return "gearshape"
        }
    }
}

public struct MainWorkspaceView: View {
    // Only `engine` is read by this view's body (sidebar status footer). The others are
    // passed straight to child tabs, which observe them themselves, so observing them
    // here would re-evaluate the whole shell on every slider drag or settings write.
    let store: PersistenceStore
    let deviceManager: AudioDeviceManager
    @ObservedObject var engine: AudioEngineService
    let conductor: SessionConductor

    @State private var selectedTab: WorkspaceTab = .library

    // Studio panel toggles live here (not inside ObservatoryView) so Studio can be
    // unmounted while another tab is active without losing the user's layout choice.
    @State private var showAdvancedControls: Bool = false
    @State private var showTechnicalPanel: Bool = false

    public init(
        store: PersistenceStore,
        deviceManager: AudioDeviceManager,
        engine: AudioEngineService,
        conductor: SessionConductor
    ) {
        self.store = store
        self.deviceManager = deviceManager
        self.engine = engine
        self.conductor = conductor
    }

    public var body: some View {
        HStack(spacing: 0) {
            // Saturated orange molded-plastic shell
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("WAYSTATION")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(2.4)
                        .foregroundColor(.white)
                    Text("AUDITORY INSTRUMENT")
                        .font(.system(size: 10.5, design: .serif))
                        .foregroundColor(.white.opacity(0.82))
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)
                .padding(.bottom, 14)

                ForEach(WorkspaceTab.allCases) { tab in
                    Button(action: { selectedTab = tab }) {
                        HStack(spacing: 10) {
                            Image(systemName: tab.iconName)
                                .font(.system(size: 13))
                                .frame(width: 18)
                            Text(tab.title)
                                .font(.system(size: 12.5, weight: selectedTab == tab ? .medium : .regular))
                            Spacer()
                        }
                        .foregroundColor(.white.opacity(selectedTab == tab ? 1.0 : 0.82))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selectedTab == tab ? DORFicTheme.obsidian.opacity(0.92) : Color.white.opacity(0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selectedTab == tab ? Color.white.opacity(0.38) : Color.white.opacity(0.10), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                DORFicStamp(text: "UNIT 07 / REV C", tilt: -6)
                    .padding(.leading, 6)
                    .padding(.bottom, 10)

                // Quiet Hardware Status Footer
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(engine.playbackState == .playing ? DORFicTheme.contamCyan : DORFicTheme.mutedMoss)
                            .frame(width: 6, height: 6)
                        Text(engine.playbackState == .playing ? "Active Signal" : "Standby")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(DORFicTheme.wellText)
                    }
                    Text("\(Int(engine.currentSampleRate)) Hz • \(engine.currentDeviceName)")
                        .font(DORFicTheme.label(9.5))
                        .foregroundColor(DORFicTheme.wellText.opacity(0.72))
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DORFicTheme.obsidian)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 10)
            .frame(width: 185)
            .background(
                ZStack {
                    DORFicTheme.shellGradient
                    DORFicWeathering(opacity: 0.8)
                }
            )

            Divider().background(DORFicTheme.mutedMoss.opacity(0.25))

            // Active Workspace
            // Only the selected tab is in the view tree. Previously ObservatoryView stayed
            // mounted at opacity 0 behind Library/Settings, so every live-resize frame laid out
            // and re-rasterized two full-size scroll trees (Studio + the visible tab).
            ZStack {
                switch selectedTab {
                case .observatory:
                    ObservatoryView(
                        conductor: conductor,
                        engine: engine,
                        store: store,
                        showAdvancedControls: $showAdvancedControls,
                        showTechnicalPanel: $showTechnicalPanel
                    )
                case .library:
                    LibraryView(store: store, conductor: conductor) {
                        selectedTab = .observatory
                    }
                case .settings:
                    SettingsView(store: store, engine: engine, deviceManager: deviceManager)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.light)
    }
}

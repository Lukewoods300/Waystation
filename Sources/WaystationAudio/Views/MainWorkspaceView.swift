import SwiftUI
import WaystationAudioCore

public enum WorkspaceTab: String, CaseIterable, Identifiable {
    case observatory
    case library
    case settings

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .observatory: return "Observatory"
        case .library: return "Library"
        case .settings: return "Settings"
        }
    }

    public var iconName: String {
        switch self {
        case .observatory: return "circle.hexagongrid"
        case .library: return "books.vertical"
        case .settings: return "slider.horizontal.3"
        }
    }
}

public struct MainWorkspaceView: View {
    @ObservedObject var store: PersistenceStore
    @ObservedObject var deviceManager: AudioDeviceManager
    @ObservedObject var engine: AudioEngineService
    @ObservedObject var conductor: SessionConductor

    @State private var selectedTab: WorkspaceTab = .observatory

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
            // Compact Dark DORFic Sidebar
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("WAYSTATION")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(2.4)
                        .foregroundColor(DORFicTheme.paleGold)
                    Text("Auditory Observatory")
                        .font(.system(size: 10.5, design: .serif))
                        .foregroundColor(DORFicTheme.ash)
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
                        .foregroundColor(selectedTab == tab ? DORFicTheme.paleGold : DORFicTheme.lichen)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selectedTab == tab ? DORFicTheme.deepMoss.opacity(0.85) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(selectedTab == tab ? DORFicTheme.paleGold.opacity(0.25) : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                // Quiet Hardware Status Footer
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(engine.playbackState == .playing ? DORFicTheme.paleGold : DORFicTheme.mutedMoss)
                            .frame(width: 6, height: 6)
                        Text(engine.playbackState == .playing ? "Active Signal" : "Standby")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(DORFicTheme.parchment)
                    }
                    Text("\(Int(engine.currentSampleRate)) Hz • \(engine.currentDeviceName)")
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(DORFicTheme.ash)
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DORFicTheme.midnightForest.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 10)
            .frame(width: 185)
            .background(DORFicTheme.obsidian)

            Divider().background(DORFicTheme.mutedMoss.opacity(0.25))

            // Active Workspace
            ZStack {
                ObservatoryView(
                    conductor: conductor,
                    engine: engine,
                    store: store,
                    isVisible: selectedTab == .observatory
                )
                .opacity(selectedTab == .observatory ? 1 : 0)
                .allowsHitTesting(selectedTab == .observatory)

                if selectedTab == .library {
                    LibraryView(store: store, conductor: conductor) {
                        selectedTab = .observatory
                    }
                } else if selectedTab == .settings {
                    SettingsView(store: store, engine: engine, deviceManager: deviceManager)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.dark)
    }
}

import SwiftUI
import UniformTypeIdentifiers
import WaystationAudioCore

public struct LibraryView: View {
    @ObservedObject var store: PersistenceStore
    @ObservedObject var conductor: SessionConductor
    let onOpenObservatory: () -> Void

    @State private var selectedCategory: PresetCategory? = nil
    @State private var importStatus: String?

    public init(store: PersistenceStore, conductor: SessionConductor, onOpenObservatory: @escaping () -> Void) {
        self.store = store
        self.conductor = conductor
        self.onOpenObservatory = onOpenObservatory
    }

    private var filteredPresets: [PresetItem] {
        guard let cat = selectedCategory else { return store.presets }
        return store.presets.filter { $0.category == cat }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("LIBRARY")
                            .font(.system(size: 11, weight: .semibold))
                            .tracking(2.0)
                            .foregroundColor(DORFicTheme.paleGold.opacity(0.85))
                        Text("Curated Instruments & Compositions")
                            .font(.system(size: 20, weight: .light, design: .serif))
                            .foregroundColor(DORFicTheme.parchment)
                    }
                    Spacer()
                    Button(action: importJSON) {
                        Label("Import JSON", systemImage: "square.and.arrow.down")
                    }
                    .buttonStyle(.bordered)
                }

                if let status = importStatus {
                    Text(status)
                        .font(.system(size: 11.5))
                        .foregroundColor(DORFicTheme.paleGold)
                }

                // Category filter
                HStack(spacing: 8) {
                    filterChip("All", isSelected: selectedCategory == nil) { selectedCategory = nil }
                    ForEach(PresetCategory.allCases) { cat in
                        filterChip(cat.displayName, isSelected: selectedCategory == cat) { selectedCategory = cat }
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 14)], spacing: 14) {
                    ForEach(filteredPresets) { preset in
                        presetCard(preset)
                    }
                }
            }
            .padding(22)
        }
        .background(DORFicTheme.backgroundGradient)
    }

    private func filterChip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? DORFicTheme.obsidian : DORFicTheme.lichen)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(isSelected ? DORFicTheme.paleGold : DORFicTheme.midnightForest)
                )
                .overlay(
                    Capsule().strokeBorder(DORFicTheme.mutedMoss.opacity(0.3), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func presetCard(_ preset: PresetItem) -> some View {
        let firstStage = preset.composition.stages.first
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(preset.category.displayName.uppercased())
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(1.3)
                    .foregroundColor(DORFicTheme.warmAmber)
                Spacer()
                Text(DORFicTheme.formatDuration(preset.composition.totalDurationSeconds))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(DORFicTheme.ash)
            }

            Text(preset.name)
                .font(.system(size: 15, weight: .medium, design: .serif))
                .foregroundColor(DORFicTheme.parchment)

            Text(preset.description)
                .font(.system(size: 11.5))
                .foregroundColor(DORFicTheme.lichen)
                .lineLimit(3)

            if let st = firstStage {
                Text("\(st.stimulus.kind.displayName) • \(DORFicTheme.formatHz(st.stimulus.resolvedCarrierHz)) • Beat \(DORFicTheme.formatHz(st.stimulus.resolvedBeatHz))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(DORFicTheme.sageMist)
            }

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Button(action: {
                    conductor.startComposition(preset.composition)
                    onOpenObservatory()
                }) {
                    Label("Listen", systemImage: "play.fill")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.borderedProminent)
                .tint(DORFicTheme.agedBronze)
                .controlSize(.small)

                Button("Edit in Observatory") {
                    if let first = preset.composition.stages.first {
                        conductor.liveStimulus = first.stimulus
                        conductor.liveAmbientLayers = first.ambientLayers
                        conductor.liveAmbientGain = first.ambientGain
                        conductor.quickDurationSeconds = preset.composition.totalDurationSeconds
                        conductor.syncLiveParameters()
                    }
                    onOpenObservatory()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                if !preset.isBuiltIn {
                    Button(action: { store.deleteUserPreset(id: preset.id) }) {
                        Image(systemName: "trash")
                            .foregroundColor(DORFicTheme.ash)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(minHeight: 165)
        .dorficSurface(cornerRadius: 12)
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let comp = try store.importCompositionJSON(from: url)
                let preset = PresetItem(
                    name: comp.name,
                    category: .user,
                    description: comp.notes.isEmpty ? "Imported JSON composition" : comp.notes,
                    composition: comp,
                    isBuiltIn: false
                )
                store.saveUserPreset(preset)
                importStatus = "Imported '\(comp.name)'."
            } catch {
                importStatus = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}

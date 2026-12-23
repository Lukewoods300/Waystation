import SwiftUI
import UniformTypeIdentifiers
import WaystationAudioCore

public struct LibraryView: View {
    @ObservedObject var store: PersistenceStore
    @ObservedObject var conductor: SessionConductor
    let onOpenObservatory: () -> Void

    @AppStorage("waystation.favoritePresetIDs") private var favoritePresetIDsRaw = ""
    @AppStorage("waystation.recentPresetIDs") private var recentPresetIDsRaw = ""
    @State private var selectedCategory: PresetCategory? = nil
    @State private var searchText = ""
    @State private var showFavoritesOnly = false
    @State private var importStatus: String?

    public init(store: PersistenceStore, conductor: SessionConductor, onOpenObservatory: @escaping () -> Void) {
        self.store = store
        self.conductor = conductor
        self.onOpenObservatory = onOpenObservatory
    }

    private var favoriteIDs: Set<String> {
        Set(favoritePresetIDsRaw.split(separator: ",").map(String.init))
    }

    private var recentIDs: [String] {
        recentPresetIDsRaw.split(separator: ",").map(String.init)
    }

    /// Categories that currently contain at least one preset, so the filter bar never
    /// offers a chip that leads to an empty list (e.g. "Experimental" or "User" before any import).
    private var availableCategories: [PresetCategory] {
        PresetCategory.allCases.filter { category in
            store.presets.contains { $0.category == category }
        }
    }

    private var filteredPresets: [PresetItem] {
        store.presets.filter { preset in
            let matchesCategory = selectedCategory == nil || preset.category == selectedCategory
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty
                || preset.name.localizedCaseInsensitiveContains(query)
                || preset.description.localizedCaseInsensitiveContains(query)
                || preset.category.displayName.localizedCaseInsensitiveContains(query)
            let matchesFavorites = !showFavoritesOnly || favoriteIDs.contains(preset.id.uuidString)
            return matchesCategory && matchesSearch && matchesFavorites
        }
    }

    private var recentPresets: [PresetItem] {
        recentIDs.compactMap { id in
            store.presets.first { $0.id.uuidString == id }
        }.filter { preset in
            (selectedCategory == nil || preset.category == selectedCategory)
                && (!showFavoritesOnly || favoriteIDs.contains(preset.id.uuidString))
        }.filter { preset in
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty
                || preset.name.localizedCaseInsensitiveContains(query)
                || preset.description.localizedCaseInsensitiveContains(query)
        }
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(DORFicTheme.ash)
                    TextField("Search instruments and compositions", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(DORFicTheme.ash)
                        }
                        .buttonStyle(.plain)
                        .help("Clear search")
                    }
                }
                .padding(11)
                .background(DORFicTheme.hardwareWhite)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(searchText.isEmpty ? DORFicTheme.panelEdge : DORFicTheme.shellOrange, lineWidth: searchText.isEmpty ? 1 : 1.8))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        filterChip("All", isSelected: selectedCategory == nil) { selectedCategory = nil }
                        ForEach(availableCategories) { cat in
                            filterChip(cat.displayName, isSelected: selectedCategory == cat) { selectedCategory = cat }
                        }
                        Button {
                            showFavoritesOnly.toggle()
                        } label: {
                            Label("Favorites", systemImage: showFavoritesOnly ? "star.fill" : "star")
                                .font(.system(size: 11.5, weight: showFavoritesOnly ? .semibold : .regular))
                                .foregroundColor(showFavoritesOnly ? DORFicTheme.obsidian : DORFicTheme.lichen)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(showFavoritesOnly ? DORFicTheme.paleGold : DORFicTheme.midnightForest))
                        }
                        .buttonStyle(.plain)
                    }
                }

                if let status = importStatus {
                    Text(status)
                        .font(.system(size: 11.5))
                        .foregroundColor(DORFicTheme.paleGold)
                }

                if !recentPresets.isEmpty && searchText.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        DORFicSectionLabel("Recently Played", subtitle: "Pick up where you left off")
                        ForEach(Array(recentPresets.prefix(4))) { preset in
                            recentPresetRow(preset)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    DORFicSectionLabel(showFavoritesOnly ? "Your Favorites" : "Explore", subtitle: "\(filteredPresets.count) available")
                    if filteredPresets.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(searchText.isEmpty ? "Nothing in this collection yet" : "No matching presets")
                                .font(DORFicTheme.display(15))
                                .foregroundColor(DORFicTheme.parchment)
                            Text(searchText.isEmpty ? "Try another category or import a composition." : "Try a different search term or clear the category filter.")
                                .font(.system(size: 11.5))
                                .foregroundColor(DORFicTheme.ash)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(18)
                        .dorficSurface(cornerRadius: 12)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: 14)], spacing: 14) {
                            ForEach(filteredPresets) { preset in
                                presetCard(preset)
                            }
                        }
                    }
                }
            }
            .padding(22)
        }
        .background(DORFicPageBackground(variant: .library))
        .onChange(of: availableCategories) { categories in
            // e.g. the last imported preset was deleted while its category chip was selected.
            if let selected = selectedCategory, !categories.contains(selected) {
                selectedCategory = nil
            }
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("LISTEN")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(2.0)
                    .foregroundColor(DORFicTheme.shellOrange)
                Text("Choose a sound. Settle in.")
                    .font(DORFicTheme.display(22))
                    .foregroundColor(DORFicTheme.parchment)
                Text("Curated signals and longer-form compositions.")
                    .font(.system(size: 11.5))
                    .foregroundColor(DORFicTheme.lichen)
            }
            Spacer()
            Button(action: importJSON) {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .overlay(alignment: .topLeading) {
            // The one off-grid element on this screen, beside the title and clear of the Import button.
            DORFicSticker(lines: ["INDEX", "HAND SORTED / NO. 0471"], tilt: -4, seed: 13)
                .offset(x: 360, y: -6)
        }
    }

    private func filterChip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: isSelected ? .semibold : .regular))
                .foregroundColor(isSelected ? DORFicTheme.obsidian : DORFicTheme.lichen)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(isSelected ? DORFicTheme.paleGold : DORFicTheme.midnightForest))
                .overlay(Capsule().strokeBorder(DORFicTheme.mutedMoss.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func recentPresetRow(_ preset: PresetItem) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform")
                .foregroundColor(DORFicTheme.shellOrange)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(DORFicTheme.parchment)
                    .lineLimit(1)
                Text("\(preset.category.displayName) · \(DORFicTheme.formatDuration(preset.composition.totalDurationSeconds))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(DORFicTheme.ash)
            }
            Spacer()
            Button {
                startListening(to: preset)
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.system(size: 10.5))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .dorficSurface(cornerRadius: 9)
    }

    private func presetCard(_ preset: PresetItem) -> some View {
        let firstStage = preset.composition.stages.first
        let isFavorite = favoriteIDs.contains(preset.id.uuidString)
        let isSelected = conductor.activeComposition?.name == preset.composition.name && conductor.engine.playbackState != .stopped
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(preset.category.displayName.uppercased())
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(1.3)
                    .foregroundColor(DORFicTheme.shellOrange)
                if isSelected {
                    Text("ACTIVE")
                        .font(DORFicTheme.label(8))
                        .foregroundColor(DORFicTheme.contamCyan)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .overlay(Capsule().stroke(DORFicTheme.contamCyan.opacity(0.75), lineWidth: 0.8))
                }
                Spacer()
                Text(DORFicTheme.formatDuration(preset.composition.totalDurationSeconds))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(DORFicTheme.ash)
                Button {
                    toggleFavorite(preset)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .foregroundColor(isFavorite ? DORFicTheme.paleGold : DORFicTheme.ash)
                }
                .buttonStyle(.plain)
                .help(isFavorite ? "Remove from favorites" : "Add to favorites")
            }

            Text(preset.name)
                .font(.system(size: 15, weight: .medium, design: .serif))
                .foregroundColor(DORFicTheme.parchment)

            Text(preset.description)
                .font(.system(size: 11.5))
                .foregroundColor(DORFicTheme.lichen)
                .lineLimit(3)

            if let stage = firstStage {
                Text("\(stage.stimulus.kind.displayName) • \(DORFicTheme.formatHz(stage.stimulus.resolvedCarrierHz)) • Beat \(DORFicTheme.formatHz(stage.stimulus.resolvedBeatHz))")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(DORFicTheme.sageMist)
            }

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Button {
                    startListening(to: preset)
                } label: {
                    Label("Listen", systemImage: "play.fill")
                        .font(.system(size: 11.5))
                }
                .buttonStyle(.borderedProminent)
                .tint(DORFicTheme.agedBronze)
                .controlSize(.small)

                Button("Edit first stage") {
                    editFirstStage(of: preset)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(conductor.engine.playbackState != .stopped)
                .help("Load only the first stage into Studio controls. End playback before editing.")

                Spacer()

                if !preset.isBuiltIn {
                    Button(action: { store.deleteUserPreset(id: preset.id) }) {
                        Image(systemName: "trash")
                            .foregroundColor(DORFicTheme.ash)
                    }
                    .buttonStyle(.plain)
                    .help("Delete imported preset")
                }
            }
        }
        .padding(14)
        .frame(minHeight: 175)
        .dorficSurface(cornerRadius: 12, highlight: isSelected, worn: false)
    }

    private func startListening(to preset: PresetItem) {
        conductor.startComposition(preset.composition)
        var ids = recentIDs.filter { $0 != preset.id.uuidString }
        ids.insert(preset.id.uuidString, at: 0)
        recentPresetIDsRaw = ids.prefix(8).joined(separator: ",")
        onOpenObservatory()
    }

    private func editFirstStage(of preset: PresetItem) {
        guard let first = preset.composition.stages.first else { return }
        conductor.liveStimulus = first.stimulus
        conductor.liveAmbientLayers = first.ambientLayers
        conductor.liveAmbientGain = first.ambientGain
        conductor.quickDurationSeconds = min(3600, max(60, first.durationSeconds))
        conductor.prepareLiveEditing()
        conductor.syncLiveParameters()
        onOpenObservatory()
    }

    private func toggleFavorite(_ preset: PresetItem) {
        var ids = favoriteIDs
        if ids.contains(preset.id.uuidString) {
            ids.remove(preset.id.uuidString)
        } else {
            ids.insert(preset.id.uuidString)
        }
        favoritePresetIDsRaw = ids.sorted().joined(separator: ",")
    }

    private func importJSON() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let composition = try store.importCompositionJSON(from: url)
                let preset = PresetItem(
                    name: composition.name,
                    category: .user,
                    description: composition.notes.isEmpty ? "Imported JSON composition" : composition.notes,
                    composition: composition,
                    isBuiltIn: false
                )
                store.saveUserPreset(preset)
                importStatus = "Imported '\(composition.name)'."
            } catch {
                importStatus = "Import failed: \(error.localizedDescription)"
            }
        }
    }
}

import Foundation

/// Complete local archive bundle for backup & restore.
public struct WaystationBackupArchive: Codable {
    public var exportedAt: Date
    public var userPresets: [PresetItem]
    public var settings: AppSettings

    public init(
        exportedAt: Date = Date(),
        userPresets: [PresetItem],
        settings: AppSettings
    ) {
        self.exportedAt = exportedAt
        self.userPresets = userPresets
        self.settings = settings
    }
}

/// Offline-first local JSON persistence store in Application Support.
public final class PersistenceStore: ObservableObject {
    @Published public var presets: [PresetItem] = []
    @Published public var settings: AppSettings = AppSettings()

    public let baseDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(baseDirectory: URL? = nil) {
        if let dir = baseDirectory {
            self.baseDirectory = dir
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.baseDirectory = appSupport.appendingPathComponent("WaystationAudio", isDirectory: true)
        }

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        try? FileManager.default.createDirectory(at: self.baseDirectory, withIntermediateDirectories: true)
        loadAll()
    }

    public func loadAll() {
        let userPresets: [PresetItem] = load(filename: "user_presets.json") ?? []
        self.presets = StarterPresets.all() + userPresets.filter { !$0.isBuiltIn }
        self.settings = load(filename: "settings.json") ?? AppSettings()
    }

    public func saveUserPreset(_ preset: PresetItem) {
        var copy = preset
        copy.isBuiltIn = false
        if let idx = presets.firstIndex(where: { $0.id == copy.id && !$0.isBuiltIn }) {
            presets[idx] = copy
        } else {
            presets.append(copy)
        }
        persistUserPresets()
    }

    public func deleteUserPreset(id: UUID) {
        presets.removeAll { $0.id == id && !$0.isBuiltIn }
        persistUserPresets()
    }

    public func saveSettings() {
        save(settings, filename: "settings.json")
    }

    // MARK: - JSON Import / Export & Backup

    public func exportCompositionJSON(_ composition: SessionComposition, to url: URL) throws {
        let data = try encoder.encode(composition)
        try data.write(to: url, options: .atomic)
    }

    public func importCompositionJSON(from url: URL) throws -> SessionComposition {
        let data = try Data(contentsOf: url)
        var comp = try decoder.decode(SessionComposition.self, from: data)
        comp.id = UUID()
        comp.updatedAt = Date()
        return comp
    }

    public func exportBackupArchive(to url: URL) throws {
        let archive = WaystationBackupArchive(
            userPresets: presets.filter { !$0.isBuiltIn },
            settings: settings
        )
        let data = try encoder.encode(archive)
        try data.write(to: url, options: .atomic)
    }

    public func importBackupArchive(from url: URL) throws {
        let data = try Data(contentsOf: url)
        let archive = try decoder.decode(WaystationBackupArchive.self, from: data)
        self.presets = StarterPresets.all() + archive.userPresets.filter { !$0.isBuiltIn }
        self.settings = archive.settings
        persistUserPresets()
        save(settings, filename: "settings.json")
    }

    private func persistUserPresets() {
        let userOnly = presets.filter { !$0.isBuiltIn }
        save(userOnly, filename: "user_presets.json")
    }

    private func save<T: Encodable>(_ value: T, filename: String) {
        let url = baseDirectory.appendingPathComponent(filename)
        if let data = try? encoder.encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private func load<T: Decodable>(filename: String) -> T? {
        let url = baseDirectory.appendingPathComponent(filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }
}

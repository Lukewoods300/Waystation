import Foundation

/// Optional continuous frequency ramp applied across a stage.
public struct FrequencyRampConfig: Codable, Equatable, Hashable {
    public var isEnabled: Bool
    public var targetCarrierHz: Double
    public var targetBeatHz: Double

    public init(
        isEnabled: Bool = false,
        targetCarrierHz: Double = 220.0,
        targetBeatHz: Double = 8.0
    ) {
        self.isEnabled = isEnabled
        self.targetCarrierHz = targetCarrierHz
        self.targetBeatHz = targetBeatHz
    }
}

/// A single sequential stage inside a SessionComposition.
public struct SessionStage: Codable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var durationSeconds: Double
    public var stimulus: StimulusParameters
    public var ambientLayers: [AmbientLayerConfig]
    public var ambientGain: Double
    public var frequencyRamp: FrequencyRampConfig?
    public var transitionDurationSeconds: Double

    public init(
        id: UUID = UUID(),
        name: String = "Stage",
        durationSeconds: Double = 300.0,
        stimulus: StimulusParameters = StimulusParameters(),
        ambientLayers: [AmbientLayerConfig] = [],
        ambientGain: Double = 0.25,
        frequencyRamp: FrequencyRampConfig? = nil,
        transitionDurationSeconds: Double = 5.0
    ) {
        self.id = id
        self.name = name
        self.durationSeconds = max(1.0, durationSeconds)
        self.stimulus = stimulus
        self.ambientLayers = ambientLayers
        self.ambientGain = min(max(ambientGain, 0.0), 1.0)
        self.frequencyRamp = frequencyRamp
        self.transitionDurationSeconds = max(0.0, transitionDurationSeconds)
    }
}

/// A complete multi-stage auditory composition.
public struct SessionComposition: Codable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var notes: String
    public var stages: [SessionStage]
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        name: String = "Untitled Composition",
        notes: String = "",
        stages: [SessionStage] = [SessionStage()],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.notes = notes
        self.stages = stages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var totalDurationSeconds: Double {
        stages.reduce(0.0) { $0 + $1.durationSeconds }
    }
}

public enum PresetCategory: String, Codable, CaseIterable, Identifiable {
    case binaural
    case pureTone
    case ambient
    case sweep
    case experimental
    case user

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .binaural: return "Binaural"
        case .pureTone: return "Pure Tone"
        case .ambient: return "Ambient"
        case .sweep: return "Sweep"
        case .experimental: return "Experimental"
        case .user: return "User"
        }
    }
}

/// Curated or user-saved preset wrapping a SessionComposition.
public struct PresetItem: Codable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var category: PresetCategory
    public var description: String
    public var composition: SessionComposition
    public var isBuiltIn: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        category: PresetCategory,
        description: String,
        composition: SessionComposition,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.composition = composition
        self.isBuiltIn = isBuiltIn
    }
}

/// Reproducible log of a completed or stopped listening session.
public struct SessionRecord: Codable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var compositionName: String
    public var startedAt: Date
    public var endedAt: Date
    public var actualDurationSeconds: Double
    public var sampleRate: Double
    public var outputGain: Double
    public var primaryStimulus: StimulusParameters
    public var ambientLayers: [AmbientLayerConfig]
    public var stages: [SessionStage]
    public var randomizationSeed: UInt64?
    public var conditionLabel: String?

    public init(
        id: UUID = UUID(),
        compositionName: String,
        startedAt: Date,
        endedAt: Date,
        actualDurationSeconds: Double,
        sampleRate: Double,
        outputGain: Double,
        primaryStimulus: StimulusParameters,
        ambientLayers: [AmbientLayerConfig],
        stages: [SessionStage],
        randomizationSeed: UInt64? = nil,
        conditionLabel: String? = nil
    ) {
        self.id = id
        self.compositionName = compositionName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.actualDurationSeconds = actualDurationSeconds
        self.sampleRate = sampleRate
        self.outputGain = outputGain
        self.primaryStimulus = primaryStimulus
        self.ambientLayers = ambientLayers
        self.stages = stages
        self.randomizationSeed = randomizationSeed
        self.conditionLabel = conditionLabel
    }
}

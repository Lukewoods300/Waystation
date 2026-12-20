import Foundation

/// Persisted application preferences with conservative audio defaults.
public struct AppSettings: Codable, Equatable, Hashable {
    public var preferredDeviceUID: String?
    public var defaultOutputGain: Double
    public var reduceMotionOverride: Bool

    // Removed unused persisted keys (defaultFadeInSeconds, defaultFadeOutSeconds,
    // showTechnicalPanel, acknowledgeSPLDisclaimer). Existing settings.json files and
    // backups that still contain them decode fine; unknown keys are ignored.
    public init(
        preferredDeviceUID: String? = nil,
        defaultOutputGain: Double = 0.25,
        reduceMotionOverride: Bool = false
    ) {
        self.preferredDeviceUID = preferredDeviceUID
        self.defaultOutputGain = min(max(defaultOutputGain, 0.0), 1.0)
        self.reduceMotionOverride = reduceMotionOverride
    }
}

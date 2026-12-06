import Foundation

/// Persisted application preferences with conservative audio defaults.
public struct AppSettings: Codable, Equatable, Hashable {
    public var preferredDeviceUID: String?
    public var defaultOutputGain: Double
    public var defaultFadeInSeconds: Double
    public var defaultFadeOutSeconds: Double
    public var showTechnicalPanel: Bool
    public var reduceMotionOverride: Bool
    public var acknowledgeSPLDisclaimer: Bool

    public init(
        preferredDeviceUID: String? = nil,
        defaultOutputGain: Double = 0.25,
        defaultFadeInSeconds: Double = 2.0,
        defaultFadeOutSeconds: Double = 3.0,
        showTechnicalPanel: Bool = false,
        reduceMotionOverride: Bool = false,
        acknowledgeSPLDisclaimer: Bool = false
    ) {
        self.preferredDeviceUID = preferredDeviceUID
        self.defaultOutputGain = min(max(defaultOutputGain, 0.0), 1.0)
        self.defaultFadeInSeconds = max(0.0, defaultFadeInSeconds)
        self.defaultFadeOutSeconds = max(0.0, defaultFadeOutSeconds)
        self.showTechnicalPanel = showTechnicalPanel
        self.reduceMotionOverride = reduceMotionOverride
        self.acknowledgeSPLDisclaimer = acknowledgeSPLDisclaimer
    }
}

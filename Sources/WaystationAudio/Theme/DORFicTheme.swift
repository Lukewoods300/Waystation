import SwiftUI

/// Dark DORFic visual system: obsidian, midnight forest, muted moss, and vivid DORFic orange.
public enum DORFicTheme {
    // MARK: - Core Palette
    public static let obsidian = Color(red: 0.035, green: 0.043, blue: 0.039)       // #090B0A
    public static let midnightForest = Color(red: 0.055, green: 0.075, blue: 0.067) // #0E1311
    public static let darkEarth = Color(red: 0.078, green: 0.102, blue: 0.086)      // #141A16
    public static let deepMoss = Color(red: 0.106, green: 0.141, blue: 0.118)       // #1B241E
    public static let mutedMoss = Color(red: 0.290, green: 0.365, blue: 0.306)      // #4A5D4E
    public static let sageMist = Color(red: 0.451, green: 0.529, blue: 0.467)       // #738777

    public static let agedBronze = Color(red: 0.620, green: 0.220, blue: 0.043)     // #9E380B (deep DORFic rust)
    public static let warmAmber = Color(red: 0.851, green: 0.306, blue: 0.059)      // #D94E0F (burnt DORFic orange)
    public static let paleGold = Color(red: 1.000, green: 0.420, blue: 0.102)       // #FF6B1A (bright DORFic orange)

    public static let parchment = Color(red: 0.902, green: 0.886, blue: 0.847)      // #E6E2D8
    public static let lichen = Color(red: 0.639, green: 0.659, blue: 0.620)         // #A3A89E
    public static let ash = Color(red: 0.427, green: 0.455, blue: 0.420)            // #6D746B

    public static let cinnabar = Color(red: 0.788, green: 0.357, blue: 0.259)       // #C95B42

    // MARK: - Gradients
    public static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [obsidian, midnightForest, darkEarth.opacity(0.95)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: - Formatting
    public static func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    public static func formatHz(_ hz: Double) -> String {
        if hz >= 100 {
            return String(format: "%.1f Hz", hz)
        }
        return String(format: "%.2f Hz", hz)
    }
}

public struct DORFicSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var highlight: Bool = false

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(DORFicTheme.midnightForest.opacity(0.88))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlight
                            ? DORFicTheme.paleGold.opacity(0.32)
                            : DORFicTheme.mutedMoss.opacity(0.24),
                        lineWidth: 1
                    )
            )
    }
}

public extension View {
    func dorficSurface(cornerRadius: CGFloat = 14, highlight: Bool = false) -> some View {
        modifier(DORFicSurfaceModifier(cornerRadius: cornerRadius, highlight: highlight))
    }
}

public struct DORFicSectionLabel: View {
    public let title: String
    public var subtitle: String? = nil

    public init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold, design: .default))
                .tracking(1.6)
                .foregroundColor(DORFicTheme.paleGold.opacity(0.85))
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(DORFicTheme.lichen)
            }
        }
    }
}

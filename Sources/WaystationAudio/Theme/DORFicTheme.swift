import SwiftUI

/// Shared DORFic industrial design system. Orange is the primary field;
/// warm white is the working surface; charcoal is reserved for instrument wells.
public enum DORFicTheme {
    // MARK: - Core Palette
    public static let shellOrange = Color(red: 1.000, green: 0.302, blue: 0.000) // #FF4D00
    public static let signalOrange = Color(red: 1.000, green: 0.416, blue: 0.000) // #FF6A00
    public static let orangeHighlight = Color(red: 1.000, green: 0.565, blue: 0.290)
    public static let orangeShadow = Color(red: 0.690, green: 0.180, blue: 0.015)

    // Legacy semantic names retained so every existing view shares this palette.
    public static let obsidian = Color(red: 0.075, green: 0.078, blue: 0.082) // instrument well
    public static let midnightForest = Color(red: 0.985, green: 0.978, blue: 0.956)
    public static let darkEarth = Color(red: 0.940, green: 0.925, blue: 0.890)
    public static let deepMoss = shellOrange
    public static let mutedMoss = Color(red: 0.790, green: 0.275, blue: 0.055)
    public static let sageMist = Color(red: 1.000, green: 0.720, blue: 0.535)

    public static let agedBronze = shellOrange
    public static let warmAmber = signalOrange
    public static let paleGold = Color(red: 1.000, green: 0.302, blue: 0.000)

    public static let parchment = Color(red: 0.105, green: 0.102, blue: 0.096)
    public static let lichen = Color(red: 0.315, green: 0.300, blue: 0.278)
    public static let ash = Color(red: 0.470, green: 0.445, blue: 0.410)
    public static let cinnabar = Color(red: 0.720, green: 0.115, blue: 0.075)
    public static let hardwareWhite = Color(red: 1.000, green: 0.993, blue: 0.975)
    public static let panelEdge = Color(red: 0.820, green: 0.790, blue: 0.745)
    public static let wellText = Color(red: 0.965, green: 0.950, blue: 0.915)

    // MARK: - Type Scale
    public static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }

    public static func label(_ size: CGFloat = 10) -> Font {
        .system(size: size, weight: .bold, design: .monospaced)
    }

    public static func readout(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    // MARK: - Fields
    public static var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [hardwareWhite, midnightForest, darkEarth],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var shellGradient: LinearGradient {
        LinearGradient(
            colors: [orangeHighlight, shellOrange, orangeShadow],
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
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }

    public static func formatHz(_ hz: Double) -> String {
        if hz >= 100 { return String(format: "%.1f Hz", hz) }
        return String(format: "%.2f Hz", hz)
    }
}

/// Molded hardware panel: restrained bevel, inset edge and static screw heads.
/// All decoration is vector-based and has no periodic rendering work.
public struct DORFicSurfaceModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var highlight: Bool = false

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [DORFicTheme.hardwareWhite, DORFicTheme.midnightForest],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        highlight ? DORFicTheme.shellOrange.opacity(0.75) : DORFicTheme.panelEdge,
                        lineWidth: highlight ? 1.5 : 1
                    )
            )
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color.white.opacity(0.88))
                    .frame(height: 1)
                    .padding(.horizontal, cornerRadius * 1.5)
                    .padding(.top, 1)
            }
            .overlay(alignment: .top) {
                HStack {
                    DORFicScrew()
                    Spacer()
                    DORFicScrew()
                }
                .padding(.horizontal, 7)
                .padding(.top, 4)
                .allowsHitTesting(false)
            }
    }
}

private struct DORFicScrew: View {
    var body: some View {
        ZStack {
            Circle().fill(DORFicTheme.panelEdge)
            Circle().stroke(Color.white.opacity(0.9), lineWidth: 0.55)
            Rectangle().fill(DORFicTheme.ash).frame(width: 3, height: 0.65).rotationEffect(.degrees(45))
        }
        .frame(width: 5, height: 5)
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
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(DORFicTheme.label(10.5))
                .tracking(1.5)
                .foregroundColor(DORFicTheme.shellOrange)
            if let subtitle = subtitle {
                Text(subtitle)
                    .font(.system(size: 11.5))
                    .foregroundColor(DORFicTheme.lichen)
            }
        }
    }
}

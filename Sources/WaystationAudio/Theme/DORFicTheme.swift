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
    /// Adds the tiled weathering layer under the content. Disabled for repeated cards.
    var worn: Bool = true

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [DORFicTheme.hardwareWhite, DORFicTheme.midnightForest],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    if worn {
                        DORFicWeathering(opacity: 0.30)
                            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                    }
                }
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
                DORFicScrewRow()
                    .frame(height: 12)
                    .allowsHitTesting(false)
            }
    }
}

/// Both screw heads drawn in one Canvas pass. The previous implementation built an
/// HStack of two ZStacks (3 shapes + frame + rotation each) per surface, which put
/// ~14 extra nodes per card into the view graph that SwiftUI re-measured on every
/// live-resize frame. Geometry is unchanged: 5 pt heads, 7 pt side inset, 4 pt top inset.
private struct DORFicScrewRow: View {
    var body: some View {
        Canvas { context, size in
            let radius: CGFloat = 2.5
            let centerY: CGFloat = 4 + radius
            let centers = [
                CGPoint(x: 7 + radius, y: centerY),
                CGPoint(x: size.width - 7 - radius, y: centerY)
            ]
            for center in centers {
                let head = Path(ellipseIn: CGRect(
                    x: center.x - radius,
                    y: center.y - radius,
                    width: radius * 2,
                    height: radius * 2
                ))
                context.fill(head, with: .color(DORFicTheme.panelEdge))
                context.stroke(head, with: .color(Color.white.opacity(0.9)), lineWidth: 0.55)

                // 3 pt slot rotated 45 degrees about the head center.
                var slot = Path()
                slot.move(to: CGPoint(x: center.x - 1.06, y: center.y - 1.06))
                slot.addLine(to: CGPoint(x: center.x + 1.06, y: center.y + 1.06))
                context.stroke(slot, with: .color(DORFicTheme.ash), lineWidth: 0.65)
            }
        }
    }
}

public extension View {
    func dorficSurface(cornerRadius: CGFloat = 14, highlight: Bool = false, worn: Bool = true) -> some View {
        modifier(DORFicSurfaceModifier(cornerRadius: cornerRadius, highlight: highlight, worn: worn))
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

public extension Binding where Value == Double {
    /// Snaps writes to `range.lowerBound + n * step` (the grid `Slider(step:)` used) and only
    /// forwards a write when the snapped value actually changes.
    ///
    /// On macOS, `Slider(value:in:step:)` is backed by an NSSlider with one tick mark per step,
    /// so wide ranges at fine steps create hundreds of tick marks that are laid out on every
    /// resize frame. Quantizing in the binding keeps stored values on the same grid without ticks.
    func quantized(in range: ClosedRange<Double>, step: Double) -> Binding<Double> {
        Binding<Double>(
            get: { wrappedValue },
            set: { raw in
                guard step > 0 else {
                    wrappedValue = raw
                    return
                }
                let snapped = range.lowerBound + ((raw - range.lowerBound) / step).rounded() * step
                let clamped = Swift.min(Swift.max(snapped, range.lowerBound), range.upperBound)
                if clamped != wrappedValue {
                    wrappedValue = clamped
                }
            }
        )
    }
}

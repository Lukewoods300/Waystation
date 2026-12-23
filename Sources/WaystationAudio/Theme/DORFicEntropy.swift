import SwiftUI
import AppKit
import Foundation

// DORFic entropy layer.
//
// The base theme carries DORFic's system (orange/white duotone, mono labels, hardware
// panels). This file carries its entropy: accident, collage, contour terrain, dense
// illegible micro-text, off-palette contamination, weathering, and asymmetric breaks.
//
// Rendering rules for everything in this file (these exist to protect live-resize
// performance and idle CPU):
//  - Nothing here animates, runs a timer, blurs, or uses blend modes.
//  - Every Canvas has a fixed frame, so a window resize repositions it but never changes
//    the size it draws into. Geometry (contours, blob outline) is computed once.
//  - Weathering is one pre-rendered tile, generated once from a seeded RNG.
//  - All decoration is hidden from accessibility and hit testing.

// MARK: - Contamination palette

public extension DORFicTheme {
    /// Live-signal accent. The only off-palette color used on a functional element class.
    static let contamCyan = Color(red: 0.000, green: 0.761, blue: 0.851)
    /// Decorative contaminants. Hero artifact, splatter and margins only, never near controls.
    static let contamAcid = Color(red: 0.690, green: 1.000, blue: 0.000)
    static let contamPink = Color(red: 1.000, green: 0.420, blue: 0.690)
    static let contamSun = Color(red: 1.000, green: 0.820, blue: 0.130)
    static let rust = Color(red: 0.545, green: 0.235, blue: 0.110)
    static let ink = Color(red: 0.090, green: 0.090, blue: 0.090)
}

// MARK: - Deterministic randomness

/// SplitMix64. Deterministic so the weathering tile, splatter and torn edges are
/// identical on every launch and on every layout pass.
struct DORFicRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func unit() -> Double {
        Double(next() >> 11) / 9_007_199_254_740_992.0
    }

    mutating func range(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * unit()
    }

    mutating func cg(_ lo: Double, _ hi: Double) -> CGFloat {
        CGFloat(range(lo, hi))
    }

    /// Stateless hash in [0, 1) for (seed, index). Lets shapes derive stable jitter
    /// without carrying generator state.
    static func hash(_ seed: UInt64, _ index: Int) -> Double {
        var generator = DORFicRandom(seed: seed &+ UInt64(truncatingIfNeeded: index) &* 0x632B_E59B_D9B4_E019)
        return generator.unit()
    }
}

private func dorficSmoothstep(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
    let t = min(max((x - edge0) / (edge1 - edge0), 0), 1)
    return t * t * (3 - 2 * t)
}

private func dorficPad(_ value: Int, _ width: Int) -> String {
    let text = String(value)
    if text.count >= width { return text }
    return String(repeating: "0", count: width - text.count) + text
}

// MARK: - Weathering tile

/// One 256 px square of grit: dark specks, light and dark scratches, and a decaying
/// halftone dot screen. Every feature is drawn at 3x3 wrapped offsets, so the tile is
/// seamless. It is rendered once (lazy static) and tiled by SwiftUI at low opacity.
enum DORFicWeatheringTile {
    static let pixels = 256
    static let image: NSImage = makeImage()

    private static func makeImage() -> NSImage {
        let n = pixels
        let side = CGFloat(n)
        let pointSize = NSSize(width: side / 2, height: side / 2) // 2x density, crisp on Retina
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: n,
            height: n,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return NSImage(size: pointSize)
        }
        ctx.setAllowsAntialiasing(true)

        func wrapped(_ draw: (CGFloat, CGFloat) -> Void) {
            for dy in [-side, 0, side] {
                for dx in [-side, 0, side] {
                    draw(dx, dy)
                }
            }
        }

        var rng = DORFicRandom(seed: 0xD0F1C_5EED)

        // Halftone decay: staggered dot screen whose dot size follows a periodic
        // low-frequency field, so dots swell and drop out in patches.
        let pitch: CGFloat = 8
        let cells = n / 8
        ctx.setFillColor(CGColor(red: 0.10, green: 0.07, blue: 0.05, alpha: 0.16))
        for row in 0..<cells {
            for col in 0..<cells {
                let stagger: CGFloat = row % 2 == 0 ? 0.25 : 0.75
                let x = (CGFloat(col) + stagger) * pitch
                let y = (CGFloat(row) + 0.5) * pitch
                let fx = Double(x) / Double(n)
                let fy = Double(y) / Double(n)
                let field = 0.5 + 0.5 * sin(fx * 4 * Double.pi + 0.7) * sin(fy * 6 * Double.pi + 1.9)
                if field > 0.58 {
                    let r = CGFloat((field - 0.58) / 0.42 * 1.7 + 0.25)
                    wrapped { dx, dy in
                        ctx.fillEllipse(in: CGRect(x: x + dx - r, y: y + dy - r, width: r * 2, height: r * 2))
                    }
                }
            }
        }

        // Dark specks.
        for _ in 0..<420 {
            let x = rng.cg(0, Double(n))
            let y = rng.cg(0, Double(n))
            let r = rng.cg(0.35, 1.25)
            let alpha = rng.cg(0.10, 0.42)
            ctx.setFillColor(CGColor(red: 0.09, green: 0.07, blue: 0.06, alpha: alpha))
            wrapped { dx, dy in
                ctx.fillEllipse(in: CGRect(x: x + dx - r, y: y + dy - r, width: r * 2, height: r * 2))
            }
        }

        // Scratches: mostly light (they read on the orange field), some dark rust
        // (they read on the white field). Angles cluster around one grain direction.
        for k in 0..<64 {
            let x = rng.cg(0, Double(n))
            let y = rng.cg(0, Double(n))
            let angle = rng.cg(0.20, 0.95) + (k % 7 == 0 ? rng.cg(-1.2, 1.2) : 0)
            let length = rng.cg(8, 70)
            let dxLine = cos(angle) * length
            let dyLine = sin(angle) * length
            let light = k % 3 != 0
            if light {
                ctx.setStrokeColor(CGColor(red: 1, green: 0.97, blue: 0.92, alpha: rng.cg(0.25, 0.70)))
            } else {
                ctx.setStrokeColor(CGColor(red: 0.45, green: 0.20, blue: 0.10, alpha: rng.cg(0.18, 0.45)))
            }
            ctx.setLineWidth(rng.cg(0.4, 0.9))
            wrapped { dx, dy in
                ctx.move(to: CGPoint(x: x + dx, y: y + dy))
                ctx.addLine(to: CGPoint(x: x + dx + dxLine, y: y + dy + dyLine))
                ctx.strokePath()
            }
        }

        guard let cgImage = ctx.makeImage() else {
            return NSImage(size: pointSize)
        }
        return NSImage(cgImage: cgImage, size: pointSize)
    }
}

/// Tiled grit over whatever is behind it. Hit testing and accessibility are disabled.
struct DORFicWeathering: View {
    var opacity: Double = 0.5

    var body: some View {
        Image(nsImage: DORFicWeatheringTile.image)
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Irregular panel edge

/// A rectangle whose edges wander by up to `jitter` points. Jitter is hashed from the
/// edge number and the vertex index counted from each edge's starting corner, so the top
/// and left edges keep their exact shape while a window is resized.
struct DORFicRoughRect: Shape {
    var seed: UInt64 = 7
    var jitter: CGFloat = 1.8
    var pitch: CGFloat = 20

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 4, h > 4 else { return Path(rect) }

        var points: [CGPoint] = []
        let jitterSeed = seed
        let stepSeed = seed &+ 5000

        func walk(_ edge: UInt64, _ length: CGFloat, _ place: (CGFloat, CGFloat) -> CGPoint) {
            var t: CGFloat = 0
            var i = 0
            while t < length {
                let o = CGFloat(DORFicRandom.hash(jitterSeed &+ edge &* 977, i)) * jitter
                points.append(place(t, o))
                let stretch = 0.6 + 0.8 * CGFloat(DORFicRandom.hash(stepSeed &+ edge &* 977, i))
                t += pitch * stretch
                i += 1
            }
        }

        walk(0, w) { t, o in CGPoint(x: rect.minX + t, y: rect.minY + o) }
        walk(1, h) { t, o in CGPoint(x: rect.maxX - o, y: rect.minY + t) }
        walk(2, w) { t, o in CGPoint(x: rect.maxX - t, y: rect.maxY - o) }
        walk(3, h) { t, o in CGPoint(x: rect.minX + o, y: rect.maxY - t) }

        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

// MARK: - Splatter / ink bleed

/// Paint splatter, ink bleed and a few scratches in one fixed-size Canvas. Placed as an
/// overlay it is positioned by alignment and clipped by its parent, so it never redraws
/// when the window resizes.
struct DORFicSplatter: View {
    var seed: UInt64 = 21
    var canvasSize = CGSize(width: 360, height: 110)
    var palette: [Color] = [DORFicTheme.ink, DORFicTheme.rust, Color.white]
    /// Where the heaviest drops land, in unit coordinates of the canvas.
    var origin = UnitPoint(x: 0.7, y: 0.4)

    var body: some View {
        Canvas { context, size in
            var rng = DORFicRandom(seed: seed)
            let ox = origin.x * size.width
            let oy = origin.y * size.height

            // Ink bleed: soft radial stains.
            for k in 0..<3 {
                let color = palette[k % palette.count]
                let cx = ox + rng.cg(-90, 90)
                let cy = oy + rng.cg(-30, 30)
                let r = rng.cg(26, 62)
                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                let gradient = Gradient(colors: [color.opacity(0.26), color.opacity(0)])
                context.fill(
                    Path(ellipseIn: rect),
                    with: .radialGradient(gradient, center: CGPoint(x: cx, y: cy), startRadius: 0, endRadius: r)
                )
            }

            // Spatter: density falls off with distance from the impact point.
            for k in 0..<110 {
                let angle = rng.cg(0, 2 * Double.pi)
                let falloff = CGFloat(pow(rng.unit(), 1.8))
                let distance = falloff * 150
                let x = ox + cos(angle) * distance * 1.5
                let y = oy + sin(angle) * distance * 0.7
                let radius = max(0.4, 3.0 * (1 - falloff))
                let color = palette[k % palette.count].opacity(rng.range(0.25, 0.70))
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color))
            }

            // Streaks thrown off the impact.
            var streaks = Path()
            for _ in 0..<7 {
                let angle = rng.cg(-0.5, 0.5) + (rng.unit() < 0.5 ? 0 : CGFloat.pi)
                let length = rng.cg(18, 70)
                let start = CGPoint(x: ox + rng.cg(-20, 20), y: oy + rng.cg(-12, 12))
                streaks.move(to: start)
                streaks.addLine(to: CGPoint(x: start.x + cos(angle) * length, y: start.y + sin(angle) * length * 0.4))
            }
            context.stroke(streaks, with: .color(palette[0].opacity(0.30)), lineWidth: 0.7)
        }
        .frame(width: canvasSize.width, height: canvasSize.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Margin annotation

/// Ticks and illegible micro-text for the outer margin of a page. Fixed size and meant to
/// be overlaid in a container that clips it. It only ever occupies the page gutter.
struct DORFicMarginStrip: View {
    enum Orientation {
        case vertical
        case horizontal
    }

    var orientation: Orientation
    var tint: Color = DORFicTheme.ink

    private static let length: CGFloat = 2800
    private static let thickness: CGFloat = 14

    private static let notes = [
        "WS-AUDIO / 07", "48000 HZ  L/R", "SHEET 3 OF 9", "REV C  0471", "NOT TO SCALE",
        "FIG. 12  DRIFT 0.02", "BATCH 0471-B", "+/- 0.5 CT", "FIELD NOTES / UNSORTED", "CAL 20.0 DB"
    ]

    var body: some View {
        Canvas { context, _ in
            var ticks = Path()
            var at: CGFloat = 0
            var index = 0
            while at <= Self.length {
                let size: CGFloat = index % 10 == 0 ? 7 : (index % 5 == 0 ? 5 : 2.5)
                switch orientation {
                case .vertical:
                    ticks.move(to: CGPoint(x: 2, y: at))
                    ticks.addLine(to: CGPoint(x: 2 + size, y: at))
                case .horizontal:
                    ticks.move(to: CGPoint(x: at, y: 2))
                    ticks.addLine(to: CGPoint(x: at, y: 2 + size))
                }
                at += 6
                index += 1
            }
            context.stroke(ticks, with: .color(tint.opacity(0.42)), lineWidth: 0.5)

            var note = 0
            var position: CGFloat = 40
            while position < Self.length - 120 {
                let text = Text(Self.notes[note % Self.notes.count])
                    .font(.system(size: 5.5, weight: .medium, design: .monospaced))
                    .foregroundColor(tint.opacity(0.55))
                switch orientation {
                case .vertical:
                    var rotated = context
                    rotated.translateBy(x: 10, y: position)
                    rotated.rotate(by: .degrees(90))
                    rotated.draw(text, at: .zero, anchor: .leading)
                case .horizontal:
                    context.draw(text, at: CGPoint(x: position, y: 10), anchor: .leading)
                }
                position += 190 + CGFloat(note % 3) * 23
                note += 1
            }
        }
        .frame(
            width: orientation == .vertical ? Self.thickness : Self.length,
            height: orientation == .vertical ? Self.length : Self.thickness
        )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Stickers and stamps

/// A paper label with torn edges, meant to bleed past the panel it is stuck to.
struct DORFicSticker: View {
    var lines: [String]
    var tilt: Double = -3.5
    var seed: UInt64 = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(lines.enumerated()), id: \.offset) { entry in
                Text(entry.element)
                    .font(DORFicTheme.label(entry.offset == 0 ? 9 : 7.5))
                    .tracking(entry.offset == 0 ? 1.6 : 1.0)
            }
        }
        .foregroundColor(DORFicTheme.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(DORFicRoughRect(seed: seed, jitter: 2.4, pitch: 9).fill(DORFicTheme.contamSun))
        .overlay(DORFicRoughRect(seed: seed, jitter: 2.4, pitch: 9).stroke(DORFicTheme.ink.opacity(0.65), lineWidth: 0.7))
        .rotationEffect(.degrees(tilt))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Outlined, rough-edged rubber stamp for dark or orange fields.
struct DORFicStamp: View {
    var text: String
    var tilt: Double = -6
    var color: Color = Color.white.opacity(0.78)

    var body: some View {
        Text(text)
            .font(DORFicTheme.label(8.5))
            .tracking(1.8)
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(DORFicRoughRect(seed: 5, jitter: 1.6, pitch: 8).stroke(color, lineWidth: 1))
            .rotationEffect(.degrees(tilt))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Hero artifact

/// Geometry for the hero artifact: a contour-line terrain over a torn orange field.
/// Marching squares over an analytic height field, run once on first use.
enum DORFicHeroArt {
    static let width: CGFloat = 720
    static let height: CGFloat = 620

    struct Geometry {
        let blob: Path
        let allContours: Path
        let allContoursShadow: Path
        let indexContours: Path
    }

    static let geometry: Geometry = buildGeometry()

    // MARK: Height field

    private static func terrain(_ u: Double, _ v: Double) -> Double {
        let peaks: [(Double, Double, Double, Double)] = [
            (0.30, 0.62, 0.17, 1.25),
            (0.68, 0.30, 0.14, 1.00),
            (0.78, 0.74, 0.20, 0.95),
            (0.45, 0.25, 0.10, 0.55),
            (0.14, 0.22, 0.12, 0.50)
        ]
        var f = 0.0
        for peak in peaks {
            let dx = u - peak.0
            let dy = v - peak.1
            f += peak.3 * exp(-(dx * dx + dy * dy) / (2 * peak.2 * peak.2))
        }
        f += 0.05 * sin(u * 13 + 1.3) * cos(v * 11 - 0.7)
        f += 0.035 * sin((u + v) * 23)
        return f * dorficSmoothstep(0, 0.18, u) * dorficSmoothstep(0, 0.18, v)
    }

    // MARK: Marching squares

    private static func interpolate(_ level: Double, _ a: Double, _ b: Double) -> CGFloat {
        let d = b - a
        if abs(d) < 1e-12 { return 0.5 }
        return CGFloat(min(max((level - a) / d, 0), 1))
    }

    private static func segment(_ path: inout Path, _ p: CGPoint, _ q: CGPoint) {
        path.move(to: p)
        path.addLine(to: q)
    }

    private static func addContour(
        level: Double,
        grid: [Double],
        nx: Int,
        ny: Int,
        origin: CGPoint,
        extent: CGSize,
        into path: inout Path
    ) {
        let cw = extent.width / CGFloat(nx - 1)
        let ch = extent.height / CGFloat(ny - 1)
        for j in 0..<(ny - 1) {
            for i in 0..<(nx - 1) {
                let a = grid[j * nx + i]            // top-left
                let b = grid[j * nx + i + 1]        // top-right
                let c = grid[(j + 1) * nx + i + 1]  // bottom-right
                let d = grid[(j + 1) * nx + i]      // bottom-left
                var code = 0
                if a > level { code |= 8 }
                if b > level { code |= 4 }
                if c > level { code |= 2 }
                if d > level { code |= 1 }
                if code == 0 || code == 15 { continue }

                let fi = CGFloat(i)
                let fj = CGFloat(j)
                let top = CGPoint(x: origin.x + (fi + interpolate(level, a, b)) * cw, y: origin.y + fj * ch)
                let right = CGPoint(x: origin.x + (fi + 1) * cw, y: origin.y + (fj + interpolate(level, b, c)) * ch)
                let bottom = CGPoint(x: origin.x + (fi + interpolate(level, d, c)) * cw, y: origin.y + (fj + 1) * ch)
                let left = CGPoint(x: origin.x + fi * cw, y: origin.y + (fj + interpolate(level, a, d)) * ch)

                switch code {
                case 1, 14: segment(&path, left, bottom)
                case 2, 13: segment(&path, bottom, right)
                case 3, 12: segment(&path, left, right)
                case 4, 11: segment(&path, top, right)
                case 5:
                    segment(&path, left, bottom)
                    segment(&path, top, right)
                case 6, 9: segment(&path, top, bottom)
                case 7, 8: segment(&path, left, top)
                case 10:
                    segment(&path, left, top)
                    segment(&path, bottom, right)
                default: break
                }
            }
        }
    }

    private static func buildGeometry() -> Geometry {
        let nx = 96
        let ny = 96
        var grid = [Double](repeating: 0, count: nx * ny)
        for j in 0..<ny {
            for i in 0..<nx {
                grid[j * nx + i] = terrain(Double(i) / Double(nx - 1), Double(j) / Double(ny - 1))
            }
        }

        let origin = CGPoint(x: 150, y: 120)
        let extent = CGSize(width: 570, height: 500)

        var all = Path()
        var index = Path()
        var level = 0.12
        var count = 0
        while level < 1.5 {
            var one = Path()
            addContour(level: level, grid: grid, nx: nx, ny: ny, origin: origin, extent: extent, into: &one)
            all.addPath(one)
            if count % 5 == 0 { index.addPath(one) }
            level += 0.09
            count += 1
        }
        let shadow = all.applying(CGAffineTransform(translationX: 1.2, y: 0.9))

        // Torn orange field: harmonics plus per-vertex noise.
        var rng = DORFicRandom(seed: 3)
        var blob = Path()
        let steps = 72
        for k in 0..<steps {
            let theta = Double(k) / Double(steps) * 2 * Double.pi
            var radius = 300.0
            radius += 26 * sin(3 * theta + 0.6)
            radius += 18 * sin(5 * theta + 2.1)
            radius += rng.range(-9, 9)
            let point = CGPoint(x: 520 + radius * cos(theta), y: 440 + radius * sin(theta))
            if k == 0 {
                blob.move(to: point)
            } else {
                blob.addLine(to: point)
            }
        }
        blob.closeSubpath()

        return Geometry(blob: blob, allContours: all, allContoursShadow: shadow, indexContours: index)
    }

    // MARK: Drawing

    static func draw(into context: GraphicsContext) {
        let g = geometry
        let ink = DORFicTheme.ink

        context.fill(g.blob, with: .color(DORFicTheme.shellOrange.opacity(0.93)))
        drawRust(into: context)

        drawSheet(into: context, center: CGPoint(x: 230, y: 210), size: CGSize(width: 300, height: 230),
                  degrees: -9, fill: DORFicTheme.hardwareWhite.opacity(0.62), kind: .square)
        drawSheet(into: context, center: CGPoint(x: 470, y: 170), size: CGSize(width: 260, height: 220),
                  degrees: 14, fill: Color(red: 0.965, green: 0.933, blue: 0.863).opacity(0.66), kind: .isometric)
        drawSheet(into: context, center: CGPoint(x: 300, y: 470), size: CGSize(width: 250, height: 190),
                  degrees: 3, fill: DORFicTheme.hardwareWhite.opacity(0.62), kind: .machine)

        context.stroke(g.allContoursShadow, with: .color(ink.opacity(0.28)), lineWidth: 0.6)
        context.stroke(g.allContours, with: .color(Color.white.opacity(0.85)), lineWidth: 0.7)
        context.stroke(g.indexContours, with: .color(ink.opacity(0.85)), lineWidth: 1.4)

        drawIconGrid(into: context, origin: CGPoint(x: 34, y: 548))
        drawContaminants(into: context)
        drawSpatter(into: context)
    }

    private static func drawRust(into context: GraphicsContext) {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(560, 520, 90), (430, 330, 70), (650, 200, 60)]
        for spot in spots {
            let gradient = Gradient(colors: [DORFicTheme.rust.opacity(0.34), DORFicTheme.rust.opacity(0)])
            let rect = CGRect(x: spot.0 - spot.2, y: spot.1 - spot.2, width: spot.2 * 2, height: spot.2 * 2)
            context.fill(
                Path(ellipseIn: rect),
                with: .radialGradient(gradient, center: CGPoint(x: spot.0, y: spot.1), startRadius: 0, endRadius: spot.2)
            )
        }
    }

    private enum SheetKind {
        case square
        case isometric
        case machine
    }

    private static func drawSheet(
        into context: GraphicsContext,
        center: CGPoint,
        size: CGSize,
        degrees: Double,
        fill: Color,
        kind: SheetKind
    ) {
        var layer = context
        layer.translateBy(x: center.x, y: center.y)
        layer.rotate(by: .degrees(degrees))
        let rect = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        layer.fill(Path(rect), with: .color(fill))
        layer.stroke(Path(rect), with: .color(DORFicTheme.ink.opacity(0.55)), lineWidth: 0.6)
        layer.clip(to: Path(rect))

        switch kind {
        case .square:
            drawSquareGrid(into: layer, rect: rect)
            drawMicroTable(into: layer, at: CGPoint(x: rect.minX + 12, y: rect.minY + 10))
        case .isometric:
            drawIsometricGrid(into: layer, size: size)
            let digits = microDigits(rows: 9, groups: 5, seed: 41)
            layer.draw(
                Text(digits)
                    .font(.system(size: 4.4, design: .monospaced))
                    .foregroundColor(DORFicTheme.ink.opacity(0.62)),
                at: CGPoint(x: rect.maxX - 8, y: rect.maxY - 8),
                anchor: .bottomTrailing
            )
        case .machine:
            drawDotGrid(into: layer, rect: rect)
            drawMachine(into: layer, at: CGPoint(x: -22, y: 4))
        }
    }

    private static func drawSquareGrid(into layer: GraphicsContext, rect: CGRect) {
        var lines = Path()
        var x = rect.minX
        while x <= rect.maxX {
            lines.move(to: CGPoint(x: x, y: rect.minY))
            lines.addLine(to: CGPoint(x: x, y: rect.maxY))
            x += 14
        }
        var y = rect.minY
        while y <= rect.maxY {
            lines.move(to: CGPoint(x: rect.minX, y: y))
            lines.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += 14
        }
        layer.stroke(lines, with: .color(DORFicTheme.ink.opacity(0.16)), lineWidth: 0.4)

        var crosses = Path()
        var cy = rect.minY + 14
        while cy < rect.maxY {
            var cx = rect.minX + 14
            while cx < rect.maxX {
                crosses.move(to: CGPoint(x: cx - 3.5, y: cy))
                crosses.addLine(to: CGPoint(x: cx + 3.5, y: cy))
                crosses.move(to: CGPoint(x: cx, y: cy - 3.5))
                crosses.addLine(to: CGPoint(x: cx, y: cy + 3.5))
                cx += 70
            }
            cy += 70
        }
        layer.stroke(crosses, with: .color(DORFicTheme.ink.opacity(0.55)), lineWidth: 0.6)
    }

    private static func drawIsometricGrid(into layer: GraphicsContext, size: CGSize) {
        let reach = hypot(size.width, size.height) / 2
        var lines = Path()
        for degrees in [0.0, 60.0, 120.0] {
            let rad = CGFloat(degrees) * CGFloat.pi / 180
            let dx = cos(rad)
            let dy = sin(rad)
            var s = -reach
            while s <= reach {
                let cx = -dy * s
                let cy = dx * s
                lines.move(to: CGPoint(x: cx - dx * reach, y: cy - dy * reach))
                lines.addLine(to: CGPoint(x: cx + dx * reach, y: cy + dy * reach))
                s += 16
            }
        }
        layer.stroke(lines, with: .color(DORFicTheme.ink.opacity(0.20)), lineWidth: 0.4)
    }

    private static func drawDotGrid(into layer: GraphicsContext, rect: CGRect) {
        var dots = Path()
        var y = rect.minY + 5
        while y < rect.maxY {
            var x = rect.minX + 5
            while x < rect.maxX {
                dots.addEllipse(in: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6))
                x += 9
            }
            y += 9
        }
        layer.fill(dots, with: .color(DORFicTheme.ink.opacity(0.34)))
    }

    /// Circular machine with irregularly spaced, irregularly seated bolts and rust runs.
    private static func drawMachine(into layer: GraphicsContext, at center: CGPoint) {
        let ink = DORFicTheme.ink
        func ring(_ radius: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        layer.stroke(ring(62), with: .color(ink.opacity(0.85)), lineWidth: 1.3)
        layer.stroke(ring(57), with: .color(ink.opacity(0.35)), lineWidth: 0.5)
        layer.stroke(ring(40), with: .color(ink.opacity(0.75)), lineWidth: 0.9)
        layer.fill(ring(13), with: .color(ink.opacity(0.82)))
        layer.fill(ring(4.5), with: .color(Color.white.opacity(0.9)))

        var spokes = Path()
        for k in 0..<7 {
            let theta = (Double(k) + DORFicRandom.hash(91, k) * 0.7 - 0.35) / 7 * 2 * Double.pi
            let c = CGFloat(cos(theta))
            let s = CGFloat(sin(theta))
            spokes.move(to: CGPoint(x: center.x + c * 13, y: center.y + s * 13))
            spokes.addLine(to: CGPoint(x: center.x + c * 40, y: center.y + s * 40))
        }
        layer.stroke(spokes, with: .color(ink.opacity(0.7)), lineWidth: 0.8)

        var bolts = Path()
        var slots = Path()
        var runs = Path()
        for k in 0..<11 {
            let theta = (Double(k) + DORFicRandom.hash(17, k) * 0.6 - 0.3) / 11 * 2 * Double.pi
            let radius = CGFloat(50 + DORFicRandom.hash(23, k) * 5 - 2.5)
            let p = CGPoint(x: center.x + CGFloat(cos(theta)) * radius, y: center.y + CGFloat(sin(theta)) * radius)
            bolts.addEllipse(in: CGRect(x: p.x - 2.4, y: p.y - 2.4, width: 4.8, height: 4.8))
            let slotAngle = CGFloat(DORFicRandom.hash(29, k) * Double.pi)
            slots.move(to: CGPoint(x: p.x - cos(slotAngle) * 1.7, y: p.y - sin(slotAngle) * 1.7))
            slots.addLine(to: CGPoint(x: p.x + cos(slotAngle) * 1.7, y: p.y + sin(slotAngle) * 1.7))
            runs.move(to: CGPoint(x: p.x + 0.5, y: p.y + 2.5))
            runs.addLine(to: CGPoint(x: p.x + 0.5, y: p.y + 2.5 + CGFloat(8 + DORFicRandom.hash(31, k) * 18)))
        }
        layer.stroke(runs, with: .color(DORFicTheme.rust.opacity(0.42)), lineWidth: 1.1)
        layer.fill(bolts, with: .color(ink.opacity(0.78)))
        layer.stroke(slots, with: .color(Color.white.opacity(0.85)), lineWidth: 0.5)
    }

    private static func microDigits(rows: Int, groups: Int, seed: UInt64) -> String {
        var rng = DORFicRandom(seed: seed)
        var lines: [String] = []
        for _ in 0..<rows {
            var cells: [String] = []
            for _ in 0..<groups {
                cells.append(dorficPad(Int(rng.range(0, 10_000)), 4))
            }
            lines.append(cells.joined(separator: " "))
        }
        return lines.joined(separator: "\n")
    }

    private static func drawMicroTable(into layer: GraphicsContext, at origin: CGPoint) {
        let rowHeight: CGFloat = 7
        let rows = 7
        let tableWidth: CGFloat = 132
        var lines = Path()
        for r in 0...rows {
            let y = origin.y + CGFloat(r) * rowHeight
            lines.move(to: CGPoint(x: origin.x, y: y))
            lines.addLine(to: CGPoint(x: origin.x + tableWidth, y: y))
        }
        for c in 0...4 {
            let x = origin.x + CGFloat(c) * tableWidth / 4
            lines.move(to: CGPoint(x: x, y: origin.y))
            lines.addLine(to: CGPoint(x: x, y: origin.y + CGFloat(rows) * rowHeight))
        }
        layer.stroke(lines, with: .color(DORFicTheme.ink.opacity(0.5)), lineWidth: 0.4)
        layer.draw(
            Text(microDigits(rows: rows, groups: 4, seed: 7))
                .font(.system(size: 4.6, design: .monospaced))
                .foregroundColor(DORFicTheme.ink.opacity(0.75)),
            at: CGPoint(x: origin.x + 2, y: origin.y + 1),
            anchor: .topLeading
        )
    }

    private static func drawIconGrid(into context: GraphicsContext, origin: CGPoint) {
        var outlines = Path()
        var solids = Path()
        let cell: CGFloat = 10
        for row in 0..<3 {
            for col in 0..<8 {
                let index = row * 8 + col
                let cx = origin.x + CGFloat(col) * cell + cell / 2
                let cy = origin.y + CGFloat(row) * cell + cell / 2
                switch Int(DORFicRandom.hash(53, index) * 5) {
                case 0:
                    outlines.addEllipse(in: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6))
                case 1:
                    outlines.addRect(CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6))
                case 2:
                    outlines.move(to: CGPoint(x: cx, y: cy - 3.2))
                    outlines.addLine(to: CGPoint(x: cx + 3.2, y: cy + 2.8))
                    outlines.addLine(to: CGPoint(x: cx - 3.2, y: cy + 2.8))
                    outlines.closeSubpath()
                case 3:
                    outlines.move(to: CGPoint(x: cx - 3, y: cy))
                    outlines.addLine(to: CGPoint(x: cx + 3, y: cy))
                    outlines.move(to: CGPoint(x: cx, y: cy - 3))
                    outlines.addLine(to: CGPoint(x: cx, y: cy + 3))
                default:
                    solids.addEllipse(in: CGRect(x: cx - 2.4, y: cy - 2.4, width: 4.8, height: 4.8))
                }
            }
        }
        context.stroke(outlines, with: .color(DORFicTheme.ink.opacity(0.62)), lineWidth: 0.7)
        context.fill(solids, with: .color(DORFicTheme.ink.opacity(0.62)))
    }

    private static func drawContaminants(into context: GraphicsContext) {
        let ink = DORFicTheme.ink

        // Cyan planet with a ring that crosses it.
        let cyanCenter = CGPoint(x: 170, y: 470)
        context.fill(
            Path(ellipseIn: CGRect(x: cyanCenter.x - 46, y: cyanCenter.y - 46, width: 92, height: 92)),
            with: .color(DORFicTheme.contamCyan)
        )
        var ring = context
        ring.translateBy(x: cyanCenter.x, y: cyanCenter.y)
        ring.rotate(by: .degrees(-18))
        ring.stroke(Path(ellipseIn: CGRect(x: -75, y: -17, width: 150, height: 34)), with: .color(ink.opacity(0.85)), lineWidth: 1)

        // Pink sphere with a highlight.
        let pinkCenter = CGPoint(x: 590, y: 110)
        context.fill(
            Path(ellipseIn: CGRect(x: pinkCenter.x - 30, y: pinkCenter.y - 30, width: 60, height: 60)),
            with: .color(DORFicTheme.contamPink)
        )
        context.fill(
            Path(ellipseIn: CGRect(x: pinkCenter.x - 17, y: pinkCenter.y - 19, width: 14, height: 10)),
            with: .color(Color.white.opacity(0.5))
        )

        // Yellow disc, partly cropped by the hero edge.
        context.fill(
            Path(ellipseIn: CGRect(x: 655 - 58, y: 330 - 58, width: 116, height: 116)),
            with: .color(DORFicTheme.contamSun.opacity(0.9))
        )

        // Acid green splash with satellite drops.
        var rng = DORFicRandom(seed: 9)
        var splash = Path()
        let steps = 72
        for k in 0..<steps {
            let theta = Double(k) / Double(steps) * 2 * Double.pi
            let radius = 34 + 7 * sin(4 * theta) + rng.range(-4, 4)
            let point = CGPoint(x: 300 + radius * cos(theta), y: 560 + radius * sin(theta))
            if k == 0 {
                splash.move(to: point)
            } else {
                splash.addLine(to: point)
            }
        }
        splash.closeSubpath()
        for _ in 0..<14 {
            let angle = rng.range(0, 2 * Double.pi)
            let distance = rng.range(42, 70)
            let r = rng.cg(1, 3.4)
            splash.addEllipse(in: CGRect(
                x: 300 + CGFloat(cos(angle) * distance) - r,
                y: 560 + CGFloat(sin(angle) * distance) - r,
                width: r * 2,
                height: r * 2
            ))
        }
        context.fill(splash, with: .color(DORFicTheme.contamAcid))
    }

    private static func drawSpatter(into context: GraphicsContext) {
        var rng = DORFicRandom(seed: 77)
        let colors = [DORFicTheme.ink, DORFicTheme.rust, Color.white]
        for k in 0..<90 {
            let angle = rng.range(0, 2 * Double.pi)
            let falloff = pow(rng.unit(), 1.7)
            let distance = falloff * 120
            let x = 150 + CGFloat(cos(angle) * distance)
            let y = 150 + CGFloat(sin(angle) * distance)
            let radius = CGFloat(max(0.4, 2.8 * (1 - falloff)))
            let color = colors[k % 3].opacity(rng.range(0.25, 0.60))
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                with: .color(color)
            )
        }
    }
}

/// The hero artifact: one large organic collage per page, anchored in dead space and
/// allowed to bleed past the window edge. Fixed-size Canvas, so it never redraws on resize.
struct DORFicHero: View {
    var body: some View {
        Canvas { context, _ in
            DORFicHeroArt.draw(into: context)
        }
        .frame(width: DORFicHeroArt.width, height: DORFicHeroArt.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Page background

/// Page field shared by Studio, Library and Settings: base gradient, weathering, one hero
/// artifact in the dead space, and margin annotation in the outer gutter only.
struct DORFicPageBackground: View {
    enum Variant {
        case studio
        case library
        case settings

        var heroAlignment: Alignment {
            switch self {
            case .studio: return .bottomTrailing
            case .library: return .bottomLeading
            case .settings: return .bottomTrailing
            }
        }

        var heroOffset: CGSize {
            switch self {
            case .studio: return CGSize(width: 150, height: 110)
            case .library: return CGSize(width: -170, height: 130)
            case .settings: return CGSize(width: 190, height: 150)
            }
        }

        var mirrored: CGFloat { self == .library ? -1 : 1 }
        var flipped: CGFloat { self == .settings ? -1 : 1 }
        var tilt: Double {
            switch self {
            case .studio: return 0
            case .library: return -5
            case .settings: return 7
            }
        }
    }

    let variant: Variant

    var body: some View {
        ZStack {
            DORFicTheme.backgroundGradient

            DORFicWeathering(opacity: 0.55)

            Color.clear
                .overlay(alignment: variant.heroAlignment) {
                    DORFicHero()
                        .scaleEffect(x: variant.mirrored, y: variant.flipped)
                        .rotationEffect(.degrees(variant.tilt))
                        .offset(variant.heroOffset)
                }
                .clipped()

            Color.clear
                .overlay(alignment: .topTrailing) {
                    DORFicMarginStrip(orientation: .vertical)
                        .padding(.trailing, 3)
                }
                .clipped()

            Color.clear
                .overlay(alignment: .bottomLeading) {
                    DORFicMarginStrip(orientation: .horizontal)
                        .padding(.bottom, 3)
                }
                .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

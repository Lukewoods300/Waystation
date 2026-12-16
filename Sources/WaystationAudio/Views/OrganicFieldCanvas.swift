import SwiftUI
import AppKit
import WaystationAudioCore

/// Living dark DORFic field visualization driven by actual stimulus parameters and RMS amplitude.
/// Represents acoustic/signal geometry only (not a neurological measurement).
public struct OrganicFieldCanvas: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @State private var isWindowVisible: Bool = true
    @State private var isApplicationVisible: Bool = true

    public let stimulus: StimulusParameters
    public let rmsProvider: () -> Double
    public let activeLayerCount: Int
    public let progress: Double
    public let isPlaying: Bool
    public let isVisible: Bool
    public let reduceMotionOverride: Bool

    // Precomputed unit-circle table for 120-step organic rings
    private static let ringSteps = 120
    private static let unitCos: [Double] = (0...120).map { cos((Double($0) / 120.0) * 2.0 * .pi) }
    private static let unitSin: [Double] = (0...120).map { sin((Double($0) / 120.0) * 2.0 * .pi) }
    private static let thetas: [Double] = (0...120).map { (Double($0) / 120.0) * 2.0 * .pi }

    public init(
        stimulus: StimulusParameters,
        rmsProvider: @escaping () -> Double,
        activeLayerCount: Int,
        progress: Double,
        isPlaying: Bool,
        isVisible: Bool = true,
        reduceMotionOverride: Bool = false
    ) {
        self.stimulus = stimulus
        self.rmsProvider = rmsProvider
        self.activeLayerCount = activeLayerCount
        self.progress = progress
        self.isPlaying = isPlaying
        self.isVisible = isVisible
        self.reduceMotionOverride = reduceMotionOverride
    }

    private var shouldAnimate: Bool {
        !systemReduceMotion && !reduceMotionOverride && isPlaying && isVisible && isWindowVisible && isApplicationVisible
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !shouldAnimate)) { timeline in
            let time = shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0.0
            let rmsLevel = isPlaying ? rmsProvider() : 0.0
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let minDim = min(size.width, size.height)
                let baseRadius = minDim * 0.28

                // 1. Atmospheric radial field
                let glowRadius = minDim * (isPlaying ? 0.52 : 0.44)
                let glowAlpha = isPlaying ? (0.16 + min(0.18, rmsLevel * 0.6)) : 0.08
                let radial = Gradient(colors: [
                    DORFicTheme.mutedMoss.opacity(glowAlpha),
                    DORFicTheme.agedBronze.opacity(glowAlpha * 0.45),
                    Color.clear
                ])
                context.fill(
                    Path(ellipseIn: CGRect(
                        x: center.x - glowRadius,
                        y: center.y - glowRadius,
                        width: glowRadius * 2,
                        height: glowRadius * 2
                    )),
                    with: .radialGradient(radial, center: center, startRadius: 4, endRadius: glowRadius)
                )

                // 2. Subtle drifting luminous particles (distant stars / forest light)
                let particleCount = 24 + min(12, activeLayerCount * 3)
                for i in 0..<particleCount {
                    let seed = Double(i) * 1.61803398875
                    let orbit = minDim * (0.14 + 0.32 * ((seed * 3.17).truncatingRemainder(dividingBy: 1.0)))
                    let speed = 0.025 + 0.02 * ((seed * 7.13).truncatingRemainder(dividingBy: 1.0))
                    let angle = seed * 6.283 + time * speed
                    let px = center.x + cos(angle) * orbit
                    let py = center.y + sin(angle * 0.93) * orbit * 0.88
                    let pSize = 1.3 + ((seed * 5.0).truncatingRemainder(dividingBy: 1.8))
                    let twinkle = 0.22 + 0.25 * sin(time * 0.7 + seed * 4.0)
                    let rect = CGRect(x: px - pSize * 0.5, y: py - pSize * 0.5, width: pSize, height: pSize)
                    let color = (i % 3 == 0) ? DORFicTheme.paleGold : DORFicTheme.sageMist
                    context.fill(Path(ellipseIn: rect), with: .color(color.opacity(twinkle)))
                }

                // 3. Organic harmonic rings driven by carrier & beat parameters
                let beat = max(0.5, min(20.0, stimulus.resolvedBeatHz))
                let carrierFactor = max(1.0, min(8.0, stimulus.resolvedCarrierHz / 120.0))
                let breath = isPlaying ? (0.035 * sin(time * 0.9) + min(0.08, rmsLevel * 0.25)) : 0.0
                let ringCount = 5

                for rIdx in 0..<ringCount {
                    let fraction = Double(rIdx) / Double(ringCount - 1)
                    let ringRadius = baseRadius * (0.68 + fraction * 0.65) * (1.0 + breath)
                    let lobes = Double(Int(round(3.0 + carrierFactor * 0.5)) + rIdx)
                    let phaseShift = time * (isPlaying ? 0.18 + beat * 0.015 : 0.0) * (rIdx % 2 == 0 ? 1.0 : -0.7)
                    let warpAmp = (isPlaying ? 4.5 + min(10.0, rmsLevel * 32.0) : 2.2) * (0.6 + fraction * 0.5)

                    var path = Path()
                    for s in 0...Self.ringSteps {
                        let theta = Self.thetas[s]
                        let organicOffset = sin(theta * lobes + phaseShift) * warpAmp
                            + cos(theta * 2.0 - phaseShift * 0.6) * (warpAmp * 0.45)
                        let r = ringRadius + organicOffset
                        let pt = CGPoint(x: center.x + Self.unitCos[s] * r, y: center.y + Self.unitSin[s] * r)
                        if s == 0 {
                            path.move(to: pt)
                        } else {
                            path.addLine(to: pt)
                        }
                    }
                    path.closeSubpath()

                    let strokeColor = rIdx == 0
                        ? DORFicTheme.paleGold.opacity(isPlaying ? 0.45 : 0.22)
                        : DORFicTheme.mutedMoss.opacity(isPlaying ? (0.42 - fraction * 0.22) : 0.20)
                    context.stroke(path, with: .color(strokeColor), lineWidth: rIdx == 0 ? 1.3 : 0.9)
                }

                // 4. Session progress arc (delicate bronze filament)
                if progress > 0.001 {
                    var arc = Path()
                    arc.addArc(
                        center: center,
                        radius: baseRadius * 1.44,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(-90 + 360.0 * progress),
                        clockwise: false
                    )
                    context.stroke(
                        arc,
                        with: .color(DORFicTheme.warmAmber.opacity(0.55)),
                        style: StrokeStyle(lineWidth: 1.5, lineCap: .round)
                    )
                }
            }
        }
        .onAppear {
            isApplicationVisible = !NSApp.isHidden
            refreshWindowVisibility()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didChangeOcclusionStateNotification)) { note in
            updateWindowVisibility(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didMiniaturizeNotification)) { note in
            if note.object is NSWindow { isWindowVisible = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didDeminiaturizeNotification)) { note in
            updateWindowVisibility(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didHideNotification)) { _ in
            isApplicationVisible = false
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didUnhideNotification)) { _ in
            isApplicationVisible = true
            refreshWindowVisibility()
        }
    }

    private func refreshWindowVisibility() {
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            isWindowVisible = window.occlusionState.contains(.visible) && !window.isMiniaturized
        }
    }

    private func updateWindowVisibility(from notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        isWindowVisible = window.occlusionState.contains(.visible) && !window.isMiniaturized
    }
}

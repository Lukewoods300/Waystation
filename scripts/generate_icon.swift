import Foundation
import AppKit

let outPath = CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon.png"
let size = 1024
let cgSize = CGSize(width: size, height: size)

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Could not create bitmap rep")
}

NSGraphicsContext.saveGraphicsState()
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = ctx
let cg = ctx.cgContext

// Clear transparent
cg.clear(CGRect(origin: .zero, size: cgSize))

// macOS icon rounded rect inset (approx 100px margin on 1024x1024)
let inset: CGFloat = 92
let iconRect = CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2)
let cornerRadius: CGFloat = 190
let clipPath = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
cg.addPath(clipPath)
cg.clip()

// 1. Saturated DORFic orange field with subtle molded-plastic tonal depth.
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bgColors = [
    CGColor(red: 1.000, green: 0.416, blue: 0.000, alpha: 1.0),
    CGColor(red: 1.000, green: 0.302, blue: 0.000, alpha: 1.0),
    CGColor(red: 0.820, green: 0.220, blue: 0.000, alpha: 1.0)
] as CFArray
let bgGrad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 0.55, 1.0])!
let center = CGPoint(x: CGFloat(size) * 0.5, y: CGFloat(size) * 0.5)
cg.drawRadialGradient(bgGrad, startCenter: center, startRadius: 20, endCenter: center, endRadius: 520, options: [.drawsAfterEndLocation])

// 2. Restrained white atmospheric highlight, retaining the original glow geometry.
let glowColors = [
    CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.16),
    CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.055),
    CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.0)
] as CFArray
let glowGrad = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.45, 1.0])!
cg.drawRadialGradient(glowGrad, startCenter: center, startRadius: 10, endCenter: center, endRadius: 340, options: [])

// 3. Concentric organic harmonic rings
let ringRadii: [CGFloat] = [130, 195, 260, 325]
for (idx, baseR) in ringRadii.enumerated() {
    let path = CGMutablePath()
    let steps = 240
    let lobes = CGFloat(4 + idx)
    let warp: CGFloat = 7.5 + CGFloat(idx) * 2.5
    for s in 0...steps {
        let theta = (CGFloat(s) / CGFloat(steps)) * 2.0 * .pi
        let offset = sin(theta * lobes + CGFloat(idx) * 0.8) * warp + cos(theta * 2.0) * (warp * 0.4)
        let r = baseR + offset
        let pt = CGPoint(x: center.x + cos(theta) * r, y: center.y + sin(theta) * r)
        if s == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
    }
    path.closeSubpath()
    cg.addPath(path)
    if idx == 0 {
        cg.setStrokeColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.98))
        cg.setLineWidth(5.5)
    } else if idx == 1 {
        cg.setStrokeColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.76))
        cg.setLineWidth(3.5)
    } else {
        cg.setStrokeColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.54 - CGFloat(idx) * 0.08))
        cg.setLineWidth(2.5)
    }
    cg.strokePath()
}

// 4. Delicate cardinal observatory ticks
for i in 0..<4 {
    let angle = CGFloat(i) * (.pi / 2.0)
    let p1 = CGPoint(x: center.x + cos(angle) * 345, y: center.y + sin(angle) * 345)
    let p2 = CGPoint(x: center.x + cos(angle) * 375, y: center.y + sin(angle) * 375)
    cg.move(to: p1)
    cg.addLine(to: p2)
    cg.setStrokeColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.72))
    cg.setLineWidth(3.0)
    cg.strokePath()
}

// 5. Central luminous DORFic orange core
let coreRect = CGRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36)
cg.setFillColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 1.0))
cg.fillEllipse(in: coreRect)

// 6. Subtle outer hairline border
cg.addPath(clipPath)
cg.setStrokeColor(CGColor(red: 1.000, green: 1.000, blue: 1.000, alpha: 0.72))
cg.setLineWidth(4.0)
cg.strokePath()

NSGraphicsContext.restoreGraphicsState()

let url = URL(fileURLWithPath: outPath)
try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
guard let pngData = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}
try pngData.write(to: url)
print("Generated icon PNG at \(outPath)")

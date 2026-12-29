import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func draw(size: Int) -> CGImage? {
    let s = CGFloat(size)
    let cs = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    let margin = s * 0.055
    let rect = CGRect(x: margin, y: margin, width: s - margin * 2, height: s - margin * 2)
    let radius = s * 0.22
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.clip()
    let colors = [CGColor(red: 0.16, green: 0.35, blue: 0.95, alpha: 1), CGColor(red: 0.36, green: 0.20, blue: 0.82, alpha: 1)] as CFArray
    if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    }
    let pad = s * 0.20
    let gap = s * 0.045
    let area = CGRect(x: pad, y: pad, width: s - pad * 2, height: s - pad * 2)
    let leftW = (area.width - gap) * 0.56
    let rightW = area.width - gap - leftW
    let r = s * 0.045
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.94))
    ctx.addPath(CGPath(roundedRect: CGRect(x: area.minX, y: area.minY, width: leftW, height: area.height), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.72))
    let topH = (area.height - gap) * 0.55
    ctx.addPath(CGPath(roundedRect: CGRect(x: area.minX + leftW + gap, y: area.minY, width: rightW, height: topH), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
    ctx.addPath(CGPath(roundedRect: CGRect(x: area.minX + leftW + gap, y: area.minY + topH + gap, width: rightW, height: area.height - topH - gap), cornerWidth: r, cornerHeight: r, transform: nil))
    ctx.fillPath()
    ctx.setFillColor(CGColor(red: 0.16, green: 0.35, blue: 0.95, alpha: 0.85))
    let dot = s * 0.055
    ctx.fillEllipse(in: CGRect(x: area.minX + s * 0.045, y: area.maxY - s * 0.045 - dot, width: dot, height: dot))
    return ctx.makeImage()
}

func writePNG(_ image: CGImage, to path: String) {
    let url = URL(fileURLWithPath: path) as CFURL
    guard let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, size) in specs {
    if let img = draw(size: size) { writePNG(img, to: "\(outDir)/\(name)") }
}
print("icon set written to \(outDir)")

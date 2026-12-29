import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("make_icon: \(message)\n".utf8))
    exit(EXIT_FAILURE)
}

func render(_ master: CGImage, size: Int, colorSpace: CGColorSpace) -> CGImage {
    guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        fail("could not allocate \(size) × \(size) bitmap")
    }
    let inset = CGFloat(size) * 0.10
    let tile = CGRect(x: 0, y: 0, width: size, height: size).insetBy(dx: inset, dy: inset)
    let radius = tile.width * 0.225
    context.setShouldAntialias(true)
    context.interpolationQuality = .high
    context.addPath(CGPath(roundedRect: tile, cornerWidth: radius, cornerHeight: radius, transform: nil))
    context.clip()
    context.draw(master, in: tile)
    guard let image = context.makeImage() else {
        fail("could not render \(size) × \(size) bitmap")
    }
    return image
}

func writePNG(_ image: CGImage, to url: URL) {
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fail("could not open \(url.path) for writing")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        fail("could not write \(url.path)")
    }
}

let masterPath = "Resources/MadoIcon.png"
guard FileManager.default.fileExists(atPath: masterPath) else {
    fail("missing \(masterPath). Run this script from the repository root.")
}
let masterURL = URL(fileURLWithPath: masterPath)
guard let source = CGImageSourceCreateWithURL(masterURL as CFURL, nil),
      let master = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fail("could not decode \(masterPath)")
}
guard master.width == master.height else {
    fail("\(masterPath) must be square (got \(master.width) × \(master.height))")
}
guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else {
    fail("could not open sRGB color space")
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/AppIcon.iconset"
let outputURL = URL(fileURLWithPath: outDir, isDirectory: true)
do {
    try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
} catch {
    fail("could not create \(outDir): \(error.localizedDescription)")
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (name, size) in specs {
    let image = render(master, size: size, colorSpace: colorSpace)
    writePNG(image, to: outputURL.appendingPathComponent(name))
}
print("icon set written to \(outDir)")

import AppKit

// Draws the app icon and writes Resources/AppIcon.icns: `make icon`.
let full: CGFloat = 1024, tile = CGRect(x: 100, y: 100, width: 824, height: 824)

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func round(_ r: CGRect, _ radius: CGFloat) -> CGPath { CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil) }
func fill(_ c: CGContext, _ path: CGPath, from top: CGColor, to bottom: CGColor) {
    let box = path.boundingBox
    c.saveGState(); c.addPath(path); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray, locations: nil)!,
                         start: CGPoint(x: box.midX, y: box.maxY), end: CGPoint(x: box.midX, y: box.minY), options: [])
    c.restoreGState()
}
func edge(_ c: CGContext, _ r: CGRect, _ radius: CGFloat, _ width: CGFloat, _ colour: CGColor) {
    c.addPath(round(r.insetBy(dx: width / 2, dy: width / 2), radius - width / 2))
    c.setStrokeColor(colour); c.setLineWidth(width); c.strokePath()
}
/// The rounded tile every Mac icon sits on, with its soft shadow.
func background(_ c: CGContext, from top: CGColor, to bottom: CGColor) {
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * c.ctm.a), blur: 24 * c.ctm.a, color: color(0, 0.3))
    c.addPath(round(tile, 185)); c.setFillColor(bottom); c.fillPath()
    c.restoreGState()
    fill(c, round(tile, 185), from: top, to: bottom)
}

/// Dictate's glass pill, with the orange wave at its loudest.
func draw(_ c: CGContext) {
    background(c, from: color(0x1F1F21), to: color(0x000000))
    let pill = CGRect(x: 182, y: 327, width: 660, height: 370)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -14 * c.ctm.a), blur: 40 * c.ctm.a, color: color(0, 0.45))
    c.addPath(round(pill, 185)); c.setFillColor(color(0x1C1C1E)); c.fillPath()
    c.restoreGState()
    fill(c, round(pill, 185), from: color(0x4A4A4E), to: color(0x1C1C1E))
    edge(c, pill, 185, 7, color(0xFFFFFF, 0.30))
    let heights: [CGFloat] = [76, 136, 204, 262, 204, 136, 76], width: CGFloat = 40, step: CGFloat = 70
    for (i, h) in heights.enumerated() {
        let bar = CGRect(x: 512 + CGFloat(i - 3) * step - width / 2, y: 512 - h / 2, width: width, height: h)
        fill(c, round(bar, width / 2), from: color(0xFF9A4D), to: color(0xFF6F1F))
    }
}

func png(_ pixels: Int) -> Data {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(pixels) / full, y: CGFloat(pixels) / full)
    draw(c)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let pack = Process()
pack.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
pack.arguments = ["-c", "icns", set.path, "-o", CommandLine.arguments.dropFirst().first ?? "Resources/AppIcon.icns"]
try pack.run(); pack.waitUntilExit()
try? FileManager.default.removeItem(at: set)
exit(pack.terminationStatus)

// Renders Resources/AppIcon.icns from Resources/MenuBarIcon.svg:
// the glyph in white on a dark rounded square.
// Usage: swift scripts/make-icon.swift   (or: make icon)
import AppKit

let svg = try String(contentsOfFile: "Resources/MenuBarIcon.svg", encoding: .utf8)
    .replacingOccurrences(of: "#000000", with: "#FFFFFF")
guard let glyph = NSImage(data: Data(svg.utf8)) else { fatalError("could not read the SVG") }

func render(_ pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let side = CGFloat(pixels)
    // macOS icon grid: an 824 pt square inside a 1024 pt canvas.
    let inset = side * 100 / 1024
    let cardSide = side - 2 * inset
    let card = NSBezierPath(roundedRect: NSRect(x: inset, y: inset, width: cardSide, height: cardSide),
                            xRadius: cardSide * 0.225, yRadius: cardSide * 0.225)
    NSGradient(starting: NSColor(calibratedWhite: 0.20, alpha: 1),
               ending: NSColor(calibratedWhite: 0.07, alpha: 1))!.draw(in: card, angle: -90)
    let glyphSide = cardSide * 0.62
    glyph.draw(in: NSRect(x: (side - glyphSide) / 2, y: (side - glyphSide) / 2, width: glyphSide, height: glyphSide))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let iconset = "build/AppIcon.iconset"
try? FileManager.default.removeItem(atPath: iconset)
try FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(base)x\(base).png"))
    try render(base * 2).write(to: URL(fileURLWithPath: "\(iconset)/icon_\(base)x\(base)@2x.png"))
}

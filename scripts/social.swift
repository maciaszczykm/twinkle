// Draws the picture GitHub shows when the repository is shared, 1280×640, and writes assets/social.png.
// It is made from the icon and the screenshot there, so redo that first if the panel changed.
// Usage: swift scripts/social.swift

import AppKit

let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("assets")
let panel = NSImage(contentsOf: assets.appendingPathComponent("screenshot.png"))!
let icon = NSImage(contentsOf: assets.appendingPathComponent("AppIcon.icns"))!
let bitmap = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 640, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSGraphicsContext.current!.imageInterpolation = .high
NSGradient(
  starting: NSColor(srgbRed: 0.24, green: 0.29, blue: 0.19, alpha: 1),
  ending: NSColor(srgbRed: 0.07, green: 0.09, blue: 0.07, alpha: 1))!
  .draw(in: NSRect(x: 0, y: 0, width: 1280, height: 640), angle: -70)

func text(_ string: String, _ size: CGFloat, _ weight: NSFont.Weight, _ color: NSColor, x: CGFloat, y: CGFloat) {
  string.draw(
    at: NSPoint(x: x, y: y),
    withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
}
let green = NSColor(srgbRed: 0.76, green: 0.96, blue: 0.46, alpha: 1)
let soft = NSColor(white: 1, alpha: 0.72)

icon.draw(in: NSRect(x: 62, y: 428, width: 150, height: 150))
text("Twinkle", 96, .bold, .white, x: 76, y: 308)
text("Claude and Codex profiles", 42, .semibold, .white, x: 80, y: 238)
text("in your Mac's menu bar", 42, .semibold, .white, x: 80, y: 186)
text("Work and personal apart, usage in view", 28, .regular, green, x: 80, y: 128)
text("Open source · Not affiliated with Anthropic, OpenAI or Google", 19, .regular, soft, x: 80, y: 52)

let height: CGFloat = 600
let width = height * panel.size.width / panel.size.height
panel.draw(in: NSRect(x: 1280 - width - 40, y: 20, width: width, height: height))
NSGraphicsContext.current!.flushGraphics()
try bitmap.representation(using: .png, properties: [:])!.write(to: assets.appendingPathComponent("social.png"))

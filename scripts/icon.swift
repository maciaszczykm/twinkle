// Draws Twinkle's app icon and writes assets/AppIcon.icns.
// Usage: swift scripts/icon.swift [<preview.png>]
// The icon is the menu bar's sparkle pair: a large sparkle and a small one, both green.

import AppKit

/// A four-point sparkle: four tips joined by curves that pinch in towards the centre.
func sparkle(center: NSPoint, radius: CGFloat) -> NSBezierPath {
  let path = NSBezierPath()
  let tips = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)].map { NSPoint(x: $0.0, y: $0.1) }
  path.move(to: NSPoint(x: center.x + tips[0].x * radius, y: center.y + tips[0].y * radius))
  for index in 0..<4 {
    let from = tips[index]
    let to = tips[(index + 1) % 4]
    path.curve(
      to: NSPoint(x: center.x + to.x * radius, y: center.y + to.y * radius),
      controlPoint1: NSPoint(
        x: center.x + (from.x * 0.39 + to.x * 0.07) * radius, y: center.y + (from.y * 0.39 + to.y * 0.07) * radius),
      controlPoint2: NSPoint(
        x: center.x + (to.x * 0.39 + from.x * 0.07) * radius, y: center.y + (to.y * 0.39 + from.y * 0.07) * radius))
  }
  path.close()
  return path
}

extension NSBezierPath {
  func fill(_ color: NSColor) {
    color.setFill()
    fill()
  }
}

/// The icon at `pixels` square, drawn on the standard macOS grid: a rounded square inset in the canvas.
func drawIcon(pixels: Int) -> NSBitmapImageRep {
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
    hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  defer { NSGraphicsContext.restoreGraphicsState() }

  // Everything below is laid out on a 1024 point canvas.
  let transform = NSAffineTransform()
  transform.scale(by: CGFloat(pixels) / 1024)
  transform.concat()

  let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
  NSGradient(
    starting: NSColor(srgbRed: 0.24, green: 0.27, blue: 0.35, alpha: 1),
    ending: NSColor(srgbRed: 0.11, green: 0.12, blue: 0.17, alpha: 1))!
    .draw(in: plate, angle: -90)

  // Both sparkles in the panel's green.
  let green = NSColor(srgbRed: 0.29, green: 0.87, blue: 0.50, alpha: 1)
  sparkle(center: NSPoint(x: 452, y: 452), radius: 262).fill(green)
  sparkle(center: NSPoint(x: 702, y: 702), radius: 142).fill(green)
  return bitmap
}

func write(_ bitmap: NSBitmapImageRep, to url: URL) throws {
  try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("assets")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
  try write(drawIcon(pixels: points), to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
  try write(drawIcon(pixels: points * 2), to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", assets.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()

if CommandLine.arguments.count > 1 {
  try write(drawIcon(pixels: 512), to: URL(fileURLWithPath: CommandLine.arguments[1]))
}

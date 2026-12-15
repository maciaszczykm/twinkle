// Draws Twinkle's app icon and writes assets/AppIcon.icns.
// Usage: swift scripts/icon.swift [<preview.png>]
// The menu bar waveform on an inclined, dark olive plate.
import AppKit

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
    starting: NSColor(srgbRed: 0.32, green: 0.35, blue: 0.30, alpha: 1),
    ending: NSColor(srgbRed: 0.06, green: 0.075, blue: 0.06, alpha: 1))!
    .draw(in: plate, angle: -90)

  let tilt = NSAffineTransform()
  tilt.translateX(by: 512, yBy: 512)
  tilt.rotate(byDegrees: -12)
  tilt.concat()
  let light = NSGradient(
    starting: NSColor(srgbRed: 0.93, green: 1, blue: 0.72, alpha: 1),
    ending: NSColor(srgbRed: 0.56, green: 0.85, blue: 0.12, alpha: 1))!
  let bars: [CGFloat] = [148, 310, 526, 345, 198]
  for (i, h) in bars.enumerated() {
    let r = NSRect(x: CGFloat(i - 2) * 117 - 44, y: -h / 2, width: 88, height: h)
    light.draw(in: NSBezierPath(roundedRect: r, xRadius: 44, yRadius: 44), angle: -90)
  }
  return bitmap
}

func write(_ bitmap: NSBitmapImageRep, to url: URL) throws {
  try bitmap.representation(using: .png, properties: [:])!.write(to: url)
}

let assets = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .appendingPathComponent("assets")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".iconset")
defer { try? FileManager.default.removeItem(at: iconset) }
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
guard iconutil.terminationStatus == 0 else { exit(1) }

if CommandLine.arguments.count > 1 {
  try write(drawIcon(pixels: 512), to: URL(fileURLWithPath: CommandLine.arguments[1]))
}

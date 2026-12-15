// Build the README's looping PNG from the sample panels rendered by just demo.
// The pointer illustrates the interaction without opening any real account.
import AppKit
import ImageIO
import UniformTypeIdentifiers

let paths = Array(CommandLine.arguments.dropFirst())
guard paths.count == 17 else { fatalError("Expected output, three panel states and 13 animation frames") }
let frames = paths.dropFirst().map { path in
  NSBitmapImageRep(data: FileManager.default.contents(atPath: path)!)!.cgImage!
}
let first = frames[0]
guard frames.allSatisfy({ $0.width == first.width && $0.height == first.height }) else {
  fatalError("The panel must stay the same size while switching profiles")
}

// Use panel points for pointer positions. Keep some Retina detail without shipping every source pixel.
let scale = 1.5
let width = CGFloat(first.width) / 2
let height = CGFloat(first.height) / 2
// Draw a consistent pointer even on headless builds where NSCursor has no image.
let arrow = CGMutablePath()
arrow.addLines(between: [
  .zero, CGPoint(x: 0, y: -18), CGPoint(x: 4.5, y: -13.6), CGPoint(x: 8, y: -21),
  CGPoint(x: 11.4, y: -19.4), CGPoint(x: 8, y: -12), CGPoint(x: 14.5, y: -12),
])
arrow.closeSubpath()
let row = CGPoint(x: 192, y: height - 206)
let button = CGPoint(x: width - 60, y: 101)
let start = CGPoint(x: 239, y: row.y + 50)
let out = URL(fileURLWithPath: paths[0]) as CFURL
let file = CGImageDestinationCreateWithURL(out, UTType.png.identifier as CFString, 42, nil)!
CGImageDestinationSetProperties(
  file, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)

func add(_ index: Int, delay: Double, pointer: CGPoint? = nil, click: CGFloat = 0) {
  let canvas = CGContext(
    data: nil, width: Int(width * scale), height: Int((height * scale).rounded()), bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  canvas.scaleBy(x: scale, y: scale)
  canvas.interpolationQuality = .high
  canvas.draw(frames[index], in: CGRect(x: 0, y: 0, width: width, height: height))
  if let pointer {
    let y = height - pointer.y
    if click > 0 {
      let ring = index == 1 ? NSColor.white : NSColor.black
      canvas.setStrokeColor(ring.withAlphaComponent(0.65 * (1 - click)).cgColor)
      canvas.setLineWidth(1.5)
      let radius = 4 + 16 * click
      canvas.strokeEllipse(in: CGRect(x: pointer.x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }
    canvas.translateBy(x: pointer.x, y: y)
    canvas.setShadow(offset: CGSize(width: 0, height: -1), blur: 3)
    canvas.setLineJoin(.round)
    canvas.setLineWidth(1.5)
    canvas.setStrokeColor(NSColor.white.cgColor)
    canvas.setFillColor(NSColor.black.cgColor)
    canvas.addPath(arrow)
    canvas.drawPath(using: .fillStroke)
  }
  CGImageDestinationAddImage(
    file, canvas.makeImage()!,
    [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: delay]] as CFDictionary)
}

func move(_ frame: Int, from: CGPoint, to: CGPoint, steps: Int) {
  for i in 1...steps {
    let t = (1 - cos(.pi * Double(i) / Double(steps))) / 2
    let point = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
    add(frame, delay: i == steps ? 0.28 : 0.045, pointer: point)
  }
}

add(0, delay: 1.2)
move(0, from: start, to: row, steps: 8)
for i in 1...3 { add(1, delay: i == 3 ? 1.25 : 0.075, pointer: row, click: Double(i) / 4) }
move(1, from: row, to: button, steps: 13)
add(2, delay: 0.65, pointer: button)
for i in 1...3 { add(2, delay: 0.065, pointer: button, click: Double(i) / 4) }
for i in 3..<frames.count { add(i, delay: i == frames.count - 1 ? 1.7 : 1.03 / 8) }
guard CGImageDestinationFinalize(file) else { fatalError("Could not write \(paths[0])") }

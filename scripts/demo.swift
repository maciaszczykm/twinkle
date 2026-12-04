// Joins pictures of the panel into the README's animation, an animated PNG that repeats.
// Usage: swift scripts/demo.swift <out.png> <frame.png>... (`just demo` renders the frames)

import AppKit
import ImageIO
import UniformTypeIdentifiers

let secondsPerFrame = 2.5
let paths = Array(CommandLine.arguments.dropFirst())
guard paths.count > 2 else { fatalError("Give the picture to write and at least two frames") }
let frames = paths.dropFirst().map { path in
  NSBitmapImageRep(data: FileManager.default.contents(atPath: path)!)!.cgImage!
}
// The panel's height follows its content, so each frame goes at the top of the tallest one's canvas.
let width = frames.map(\.width).max()!
let height = frames.map(\.height).max()!
let out = URL(fileURLWithPath: paths[0]) as CFURL
let file = CGImageDestinationCreateWithURL(out, UTType.png.identifier as CFString, frames.count, nil)!
CGImageDestinationSetProperties(
  file, [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGLoopCount: 0]] as CFDictionary)
for frame in frames {
  let canvas = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  canvas.draw(frame, in: CGRect(x: 0, y: height - frame.height, width: frame.width, height: frame.height))
  CGImageDestinationAddImage(
    file, canvas.makeImage()!,
    [kCGImagePropertyPNGDictionary: [kCGImagePropertyAPNGDelayTime: secondsPerFrame]] as CFDictionary)
}
guard CGImageDestinationFinalize(file) else { fatalError("Could not write \(paths[0])") }

// The menu bar item's image: the sparkle pair, and the front profile's name.

import AppKit

/// A four-point sparkle: four tips joined by curves that pinch in towards the centre.
func sparkle(center: NSPoint, radius: CGFloat) -> NSBezierPath {
  let path = NSBezierPath()
  let tips = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)].map { NSPoint(x: $0.0, y: $0.1) }
  func point(_ unit: NSPoint, _ scale: CGFloat = 1) -> NSPoint {
    NSPoint(x: center.x + unit.x * radius * scale, y: center.y + unit.y * radius * scale)
  }
  path.move(to: point(tips[0]))
  for index in 0..<4 {
    let from = tips[index]
    let to = tips[(index + 1) % 4]
    // Each control point sits close to the centre, just off the axis of its tip.
    path.curve(
      to: point(to),
      controlPoint1: NSPoint(
        x: center.x + (from.x * 0.39 + to.x * 0.07) * radius, y: center.y + (from.y * 0.39 + to.y * 0.07) * radius),
      controlPoint2: NSPoint(
        x: center.x + (to.x * 0.39 + from.x * 0.07) * radius, y: center.y + (to.y * 0.39 + from.y * 0.07) * radius))
  }
  path.close()
  return path
}

/// Twinkle's menu bar icon while no profile is in front: a large sparkle and a small one.
func menuBarIcon() -> NSImage {
  menuBarFrame(app: nil, profile: nil, progress: 0)
}

/// Where `value` is between `start` and `end`, as 0 to 1.
func phase(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
  min(max((value - start) / (end - start), 0), 1)
}

/// The menu bar item, anywhere between idle and showing a profile. At `progress` 0 it is
/// Twinkle's sparkles alone; at 1 the app's name stands next to them, followed by the profile's
/// name in a badge. In between the name unfolds and the small sparkle twinkles: it shrinks and
/// comes back. One image, so that icon and text share a centre line, and a template, so macOS
/// colours it like the other menu bar items. The apps are named, never shown by their logos.
func menuBarFrame(app: TargetApp?, profile: Profile?, progress: CGFloat) -> NSImage {
  let font = NSFont.systemFont(ofSize: 13.5, weight: .medium)
  // The app's name, then the profile's in an outlined badge.
  let black: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.black]
  let name = NSAttributedString(
    string: app?.name ?? "", attributes: black.merging([.font: font]) { $1 })
  let badgeFont = NSFont.systemFont(ofSize: 12, weight: .medium)
  let badge = profile.map {
    NSAttributedString(string: $0.title, attributes: black.merging([.font: badgeFont]) { $1 })
  }

  let height: CGFloat = 20
  let side: CGFloat = 17  // the sparkles' slot
  let nameGap: CGFloat = 5
  let badgeGap: CGFloat = 5
  let badgePadding: CGFloat = 5
  let badgeHeight: CGFloat = 16
  let textWidth = name.size().width.rounded(.up)
  let badgeWidth = badge.map { $0.size().width.rounded(.up) + 2 * badgePadding } ?? 0
  let nameWidth = textWidth + (badge == nil ? 0 : badgeGap + badgeWidth + 0.5)

  let unfolded = 1 - pow(1 - phase(progress, from: 0.1, to: 1), 2)  // eases out
  let twinkle = 1 - 0.75 * sin(.pi * phase(progress, from: 0, to: 0.7))  // the small sparkle's size

  let width = side + ((nameGap + nameWidth) * unfolded).rounded(.up)
  let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
    let slot = NSRect(x: 0, y: (height - side) / 2, width: side, height: side)
    // The sparkles are laid out on an 18 point grid.
    let grid = side / 18
    NSColor.black.setFill()
    sparkle(center: NSPoint(x: slot.minX + 7 * grid, y: slot.minY + 7 * grid), radius: 7 * grid).fill()
    sparkle(center: NSPoint(x: slot.minX + 14 * grid, y: slot.minY + 14 * grid), radius: 4 * grid * twinkle).fill()

    if unfolded > 0, let context = NSGraphicsContext.current?.cgContext {
      // Text is centred on its capital letters, which is how it looks centred next to icons.
      let baseline = ((height - font.capHeight) / 2).rounded()
      context.saveGState()
      context.clip(to: CGRect(x: slot.maxX, y: 0, width: width - slot.maxX, height: height))
      context.setAlpha(unfolded)
      name.draw(at: NSPoint(x: slot.maxX + nameGap, y: baseline + font.descender))
      if let badge {
        // The badge's text shares the name's baseline, and its outline is centred on that text.
        let frame = NSRect(
          x: slot.maxX + nameGap + textWidth + badgeGap,
          y: (baseline + badgeFont.capHeight / 2 - badgeHeight / 2).rounded(), width: badgeWidth, height: badgeHeight)
        NSColor.black.withAlphaComponent(0.8).setStroke()
        let outline = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5)
        outline.lineWidth = 1
        outline.stroke()
        badge.draw(at: NSPoint(x: frame.minX + badgePadding, y: baseline + badgeFont.descender))
      }
      context.restoreGState()
    }
    return true
  }
  image.isTemplate = true
  image.accessibilityDescription = ["Twinkle", app?.name, profile?.title].compactMap { $0 }.joined(separator: " ")
  return image
}

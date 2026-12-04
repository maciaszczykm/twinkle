// The menu bar item's image: the sparkle pair, and the front app's and profile's names.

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
/// Twinkle's sparkles alone; at 1 two lines stand next to them: the app's name, small,
/// over the profile's name. In between the lines unfold and the small sparkle twinkles: it
/// shrinks and comes back. One image, so that icon and text share a centre line, and a template,
/// so macOS colours it like the other menu bar items. The apps are named, never shown by their
/// logos.
func menuBarFrame(app: TargetApp?, profile: Profile?, progress: CGFloat) -> NSImage {
  // The two lines differ in size alone: the app's name is a small label over the profile's.
  let appFont = NSFont.systemFont(ofSize: 8, weight: .semibold)
  let profileFont = NSFont.systemFont(ofSize: 11, weight: .semibold)
  let appLine = NSAttributedString(
    string: app?.name ?? "",
    attributes: [.font: appFont, .foregroundColor: NSColor.black, .kern: 0.15])
  let profileLine = NSAttributedString(
    string: profile?.title ?? "", attributes: [.font: profileFont, .foregroundColor: NSColor.black, .kern: -0.05])

  let height: CGFloat = 20
  let side: CGFloat = 17  // the sparkles' slot
  let nameGap: CGFloat = 5
  let profileBaseline: CGFloat = 3
  let appBaseline: CGFloat = 13.5
  let nameWidth = max(appLine.size().width, profileLine.size().width).rounded(.up)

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
      context.saveGState()
      context.clip(to: CGRect(x: slot.maxX, y: 0, width: width - slot.maxX, height: height))
      context.setAlpha(unfolded)
      appLine.draw(at: NSPoint(x: slot.maxX + nameGap, y: appBaseline + appFont.descender))
      profileLine.draw(at: NSPoint(x: slot.maxX + nameGap, y: profileBaseline + profileFont.descender))
      context.restoreGState()
    }
    return true
  }
  image.isTemplate = true
  image.accessibilityDescription = ["Twinkle", app?.name, profile?.title].compactMap { $0 }.joined(separator: " ")
  return image
}

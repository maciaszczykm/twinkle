// A template mark and a single system-font label. macOS supplies selection and appearance colours.
import AppKit

func menuBarIcon() -> NSImage { menuBarFrame(profile: nil, progress: 0) }

func menuBarFrame(profile: Profile?, progress: CGFloat) -> NSImage {
  let title = profile?.title ?? ""
  let style = NSMutableParagraphStyle()
  style.lineBreakMode = .byTruncatingMiddle
  let text = NSAttributedString(
    string: title,
    attributes: [
      .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.black, .paragraphStyle: style,
    ])
  let fraction = 1 - pow(1 - progress, 3)
  let nameWidth = min(179, ceil(text.size().width))
  let width: CGFloat = 18 + (title.isEmpty ? 0 : ceil((5 + nameWidth) * fraction))
  let image = NSImage(size: NSSize(width: width, height: 20), flipped: false) { _ in
    NSColor.black.setFill()
    let bars: [CGFloat] = [4, 10, 15, 11, 6]
    for (i, h) in bars.enumerated() {
      let t = max(0, min(1, (progress - CGFloat(i) * 0.085) / 0.66))
      let height = h + (i == 2 ? -2 : 3) * sin(.pi * t)
      let rect = NSRect(x: CGFloat(i) * 3.5 + 1, y: 10 - height / 2, width: 2, height: height)
      NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
    }
    if width > 23, let context = NSGraphicsContext.current?.cgContext {
      context.saveGState()
      context.clip(to: CGRect(x: 23, y: 0, width: width - 23, height: 20))
      context.setAlpha(fraction)
      text.draw(
        with: NSRect(x: 23, y: floor(10 - text.size().height / 2), width: nameWidth, height: ceil(text.size().height)),
        options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
      context.restoreGState()
    }
    return true
  }
  image.isTemplate = true
  image.accessibilityDescription = progress == 0 || title.isEmpty ? "Twinkle" : "Twinkle · " + title
  return image
}

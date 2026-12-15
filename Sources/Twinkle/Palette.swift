// Opaque Studio surfaces adapt to appearance and system contrast without backdrop sampling.
import AppKit
import SwiftUI

private extension NSColor {
  convenience init(srgb value: UInt32) {
    self.init(
      srgbRed: CGFloat(value >> 16) / 255, green: CGFloat((value >> 8) & 255) / 255,
      blue: CGFloat(value & 255) / 255, alpha: 1)
  }
}

enum Palette {
  private static func pair(_ light: UInt32, _ dark: UInt32, contrast: Bool = false) -> Color {
    Color(
      nsColor: NSColor(name: nil) { appearance in
        let night = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if contrast && NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast { return night ? .white : .black }
        let value = night ? dark : light
        return NSColor(srgb: value)
      })
  }
  static let panel = pair(0xf1f4e5, 0x191c18)
  static let card = pair(0x222d20, 0x232720)
  static let text = pair(0x202419, 0xf6f8f2, contrast: true)
  static let muted = pair(0x535a4d, 0xb7bdb2, contrast: true)
  static let green = pair(0x466718, 0xc3f675)
  static let red = pair(0xb43b1d, 0xffb899)
  static let track = pair(0xd4dacb, 0x41463e, contrast: true)
  static let selection = pair(0xe3ebc5, 0x334127)
  static let highlight = pair(0x394a27, 0x232720)
  static let switchFill = Color(nsColor: .init(srgb: 0xbaff48))
  static let switchInk = Color(nsColor: .init(srgb: 0x18240d))
  static let lit = text.opacity(0.075)
  static let border = text.opacity(0.18)
  static func warning(_ percent: Double) -> Bool { percent >= 89.5 }
}

/// The preview has its own dark surface even when the surrounding list is light.
struct SurfaceColors: EnvironmentKey {
  let panel, text, muted, green, red, track: Color
  static let defaultValue = SurfaceColors(
    panel: Palette.panel, text: Palette.text, muted: Palette.muted,
    green: Palette.green, red: Palette.red, track: Palette.track)
  static let limelight = SurfaceColors(
    panel: Color(nsColor: .init(srgb: 0x1e271d)),
    text: Color(nsColor: .init(srgb: 0xfcfff5)), muted: Color(nsColor: .init(srgb: 0xc0caba)),
    green: Color(nsColor: .init(srgb: 0xc4f67b)), red: Color(nsColor: .init(srgb: 0xffaf8a)),
    track: Color(nsColor: .init(srgb: 0x46533f)))
}

extension EnvironmentValues {
  var surfaceColors: SurfaceColors {
    get { self[SurfaceColors.self] }
    set { self[SurfaceColors.self] = newValue }
  }
}

struct StudioButton: ButtonStyle {
  @Environment(\.surfaceColors) private var colors
  var primary = false
  var destructive = false
  @Environment(\.isEnabled) private var enabled
  @ViewState private var hovering = false

  func makeBody(configuration: Configuration) -> some View {
    let tint = destructive ? colors.red : colors.green
    configuration.label
      .font(.system(size: 12.5, weight: primary ? .semibold : .regular))
      .padding(.horizontal, primary ? 13 : 0)
      .frame(minWidth: 28, minHeight: 29)
      .foregroundStyle(primary ? colors.panel : hovering ? colors.text : colors.muted)
      .background(
        primary ? tint : hovering ? colors.text.opacity(0.075) : .clear, in: RoundedRectangle(cornerRadius: 7)
      )
      .shadow(color: primary && enabled ? tint.opacity(hovering ? 0.24 : 0.11) : .clear, radius: 6)
      .opacity(enabled ? configuration.isPressed ? 0.74 : 1 : 0.43)
      .scaleEffect(configuration.isPressed && panelMoves ? 0.97 : 1)
      .contentShape(Rectangle())
      .onHover { hovering = $0 && enabled }
      .animation(panelMoves ? .easeOut(duration: 0.14) : nil, value: hovering)
  }
}

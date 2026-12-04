// The panel's colours. It is always dark, whatever the system appearance.

import AppKit
import SwiftUI

/// A colour from its hex code, such as 0x15161A.
func hex(_ value: UInt32) -> Color {
  Color(
    red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
}

enum Palette {
  static let panel = hex(0x15161A)
  static let border = hex(0x2E3038)
  static let text = hex(0xECECF0)
  static let muted = hex(0x7C7E8A)
  static let key = hex(0xC9CAD6)
  static let label = hex(0x8B8D9A)
  static let chip = hex(0x4A4C57)  // the outline of a plan's chip
  static let lit = hex(0x24262E)  // a row under the pointer or picked with the keyboard
  // A running row is tinted by its highest usage: green, then amber, then red. Each has a grey
  // leaning its way for secondary text. The flat shade is what a logo's dot is cut out with; the
  // row and the card themselves are filled with the gradients below.
  static let running = hex(0x1D3B29)
  static let runningMuted = hex(0x8FA596)
  static let runningAmber = hex(0x3A3118)
  static let runningAmberMuted = hex(0xA89E85)
  static let runningRed = hex(0x3F2125)
  static let runningRedMuted = hex(0xAA9092)
  // A plan's chip on a tinted row or card: its text, a soft shade of the tint.
  static let runningKey = hex(0x86D3A0)
  static let runningAmberKey = hex(0xE3C46A)
  static let runningRedKey = hex(0xE89A9A)

  /// The colour for a usage percentage: green, amber from half, red from four fifths.
  static func level(_ percent: Double) -> Int { percent < 50 ? 0 : percent < 80 ? 1 : 2 }
  static let rule = hex(0x2A2C33)
  static let green = hex(0x4ADE80)
  static let amber = hex(0xFBBF24)
  static let red = hex(0xF87171)

  /// The panel's own fill: a little lighter at the top.
  static let panelFill = LinearGradient(colors: [hex(0x1B1C22), hex(0x121317)], startPoint: .top, endPoint: .bottom)

  /// A usage bar's fill by level, deep at its start and light at its end.
  static func bar(_ level: Int) -> LinearGradient {
    let stops: [(UInt32, UInt32)] = [(0x16A34A, 0x86EFAC), (0xD97706, 0xFDE047), (0xDC2626, 0xFCA5A5)]
    return LinearGradient(
      colors: [hex(stops[level].0), hex(stops[level].1)], startPoint: .leading, endPoint: .trailing)
  }

  /// A running row's tint by level, which fades out towards the row's end.
  static func rowTint(_ level: Int) -> LinearGradient {
    let stops: [(UInt32, UInt32)] = [(0x23492F, 0x1A3023), (0x463A1B, 0x2F2816), (0x4D272B, 0x33191C)]
    let (start, middle) = (hex(stops[level].0), hex(stops[level].1))
    return LinearGradient(
      stops: [
        .init(color: start, location: 0), .init(color: middle, location: 0.6),
        .init(color: middle.opacity(0.35), location: 1),
      ],
      startPoint: .leading, endPoint: .trailing)
  }

  /// The card's tint by level, which fades from its top left corner to the opposite one.
  static func cardTint(_ level: Int) -> LinearGradient {
    let stops: [[UInt32]] = [
      [0x2A5238, 0x1B3324, 0x18211C], [0x4A3C1A, 0x2F2816, 0x221F18], [0x55292E, 0x361D20, 0x231A1B],
    ]
    return LinearGradient(
      stops: [
        .init(color: hex(stops[level][0]), location: 0), .init(color: hex(stops[level][1]), location: 0.55),
        .init(color: hex(stops[level][2]), location: 1),
      ],
      startPoint: .topLeading, endPoint: .bottomTrailing)
  }

  /// The card's outline: the level's colour, fading towards the far corner.
  static func cardOutline(_ level: Int) -> LinearGradient {
    let color = [green, amber, red][level]
    return LinearGradient(colors: [color, color.opacity(0.22)], startPoint: .topLeading, endPoint: .bottomTrailing)
  }
}

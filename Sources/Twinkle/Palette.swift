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
  // A running row is tinted by its highest usage: green, then amber, then red. Each has a
  // brighter shade for the row under the pointer, and a grey leaning its way for secondary text.
  static let running = hex(0x1D3B29)
  static let runningLit = hex(0x254832)
  static let runningMuted = hex(0x8FA596)
  static let runningAmber = hex(0x3A3118)
  static let runningAmberLit = hex(0x483D1E)
  static let runningAmberMuted = hex(0xA89E85)
  static let runningRed = hex(0x3F2125)
  static let runningRedLit = hex(0x4D292D)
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
}

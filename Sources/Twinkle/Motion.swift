// The panel's motion: bars that fill as it opens, and lights that breathe.

import AppKit
import SwiftUI

/// Set for snapshots, which are still pictures: everything is drawn as it comes to rest.
var stillPanel = false

/// Whether the panel may move: not in a snapshot, and not when Reduce Motion is on.
var panelMoves: Bool { !stillPanel && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// How long after the panel opens its first bar starts to fill, and how much later each next one does.
enum Opening {
  static let start = 0.12
  static let step = 0.04
  static let fill = 0.5
}

/// A light around a view that swells and fades slowly. Without motion it is a steady light.
struct Breathing: ViewModifier {
  let color: Color
  var radius: CGFloat = 3
  var on = true
  @ViewState private var swollen = false

  func body(content: Content) -> some View {
    if on {
      content
        .shadow(color: color.opacity(swollen ? 0.85 : 0.6), radius: swollen ? radius * 1.5 : radius)
        .onAppear {
          guard panelMoves else { return }
          withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { swollen = true }
        }
    } else {
      content
    }
  }
}

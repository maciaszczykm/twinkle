import AppKit
import SwiftUI
import Testing

@testable import Twinkle

/// A view that turns its state on once it is on screen, and says what it draws with.
private struct Probe: View {
  let drawn: (Bool) -> Void
  @ViewState private var on = false

  var body: some View {
    drawn(on)
    return Color.clear.frame(width: 10, height: 10).onAppear { on = true }
  }
}

@Suite struct ViewStateTests {
  // ViewState stands in for SwiftUI's @State, so it has to do the two things that one does:
  // keep its value between redraws, and redraw the view when the value changes.
  @MainActor @Test func aChangeIsKeptAndRedrawsTheView() {
    var drawn: [Bool] = []
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [.borderless], backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Probe { drawn.append($0) })
    window.orderFrontRegardless()
    let deadline = Date().addingTimeInterval(3)
    while drawn.last != true, Date() < deadline {
      RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }
    window.orderOut(nil)

    #expect(drawn.first == false)
    #expect(drawn.last == true)
  }
}

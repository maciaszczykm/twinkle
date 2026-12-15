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

/// A zero fittingSize after replacing the root view collapses an AppKit panel. Check the same
/// hosting view across changes, including two and three limits and an interrupted navigation.
@Suite struct StudioTests {
  @MainActor @Test func selectionLightReturnsToRestAfterRapidChanges() {
    let first = KeyframeTimeline(initialValue: 0.0) { SelectionLight.pulse() }
    let interrupted = first.value(time: 0.25)
    #expect(interrupted > 0 && interrupted < 1)
    let next = KeyframeTimeline(initialValue: interrupted) { SelectionLight.pulse() }
    #expect(abs(next.value(time: 0) - interrupted) < 0.001)
    #expect(next.value(time: 0.52) > 0.99)
    #expect(next.value(time: next.duration) == 0)
  }

  @MainActor @Test func formFitsTheVisibleDesktopOnOffsetDisplays() {
    for screen in [
      NSRect(x: -1280, y: -640, width: 1280, height: 600),
      NSRect(x: 0, y: 65, width: 1024, height: 650), NSRect(x: 880, y: 940, width: 1440, height: 820),
    ] {
      for point in [
        NSPoint(x: screen.maxX - 10, y: screen.maxY + 45),
        NSPoint(x: screen.minX - 30, y: screen.minY - 10),
      ] {
        let anchor = PanelAnchor(item: NSRect(origin: point, size: NSSize(width: 22, height: 24)), visible: screen)
        for height: CGFloat in [543, 258, 275] {
          let frame = anchor.frame(for: NSSize(width: PanelView.panelWidth, height: height))
          #expect(screen.contains(frame))
          #expect(frame.maxY == screen.maxY - 5)
        }
      }
    }
  }

  @MainActor @Test func newProfileRecoversFromAnOffscreenFrame() {
    let app = Switcher()
    app.sections = sampleSections()
    let host = app.makeHostingView()
    let desktop = NSRect(x: 0, y: 60, width: 1024, height: 600)
    let anchor = PanelAnchor(item: NSRect(x: 995, y: 690, width: 25, height: 24), visible: desktop)
    app.panelAnchor = anchor
    let panel = PanelWindow(
      contentRect: anchor.frame(for: host.fittingSize),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.contentView = host
    app.window = panel
    app.hosting = host
    panel.setFrameOrigin(NSPoint(x: 1200, y: 900))
    host.rootView.actions.newProfile()
    #expect(host.rootView.page == "new")
    #expect(desktop.contains(panel.frame))
    #expect(panel.frame.maxY == anchor.top)
    #expect(panel.frame.height > 200)
    app.back()
    #expect(desktop.contains(panel.frame))
    #expect(panel.frame.maxY == anchor.top)
    panel.orderOut(nil)
  }

  @MainActor @Test func themeAppliesImmediatelyAndPersists() throws {
    let suite = "TwinkleTests." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let app = Switcher()
    let panel = PanelWindow(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    app.window = panel
    #expect(PanelTheme.saved(in: defaults) == .system)
    defaults.set("unknown", forKey: PanelTheme.key)
    #expect(PanelTheme.saved(in: defaults) == .system)
    for theme in [PanelTheme.dark, .light, .system] {
      app.setTheme(theme, defaults: defaults)
      #expect(PanelTheme.saved(in: defaults) == theme)
      #expect(panel.appearance?.name == theme.appearance?.name)
    }
  }

  @MainActor @Test func panelKeepsItsAnchorAndMeterHeight() {
    let app = Switcher()
    app.sections = sampleSections()
    app.selected = "Claude Work"
    app.frontRow = app.selected
    let host = app.makeHostingView()
    let size = host.fittingSize
    let panel = PanelWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
      defer: false)
    panel.isReleasedWhenClosed = false
    panel.contentView = host
    app.window = panel
    app.hosting = host
    app.anchorTop = panel.frame.maxY
    #expect(size.width == 440)
    #expect(size.height > 400)
    app.select(app.rows.first { $0.id == "Codex Work" }!)
    #expect(host.fittingSize == size)
    #expect(app.frontRow == "Claude Work")
    #expect(panel.frame.maxY == app.anchorTop)
    #expect(host.fittingSize == size)
    #expect(host.rootView.page == "list")
    app.showSettings()
    let settingsSize = host.fittingSize
    for setting in SettingMenu.allCases {
      app.showMenu(.setting(setting), index: 0)
      host.layoutSubtreeIfNeeded()
      #expect(host.fittingSize == settingsSize)
      app.showMenu(nil)
    }
    #expect(host.layer?.masksToBounds == true)
    #expect(host.layer?.cornerRadius == 18)
    #expect(panel.frame.maxY == app.anchorTop, "frame \(panel.frame) anchor \(app.anchorTop) size \(host.fittingSize)")
    app.back()
    #expect(panel.frame.size == size)
    panel.orderOut(nil)
  }

  @MainActor @Test func previewFrameIsIndependentOfReadings() throws {
    let app = Switcher()
    let sample = try #require(sampleSections().first?.rows.last)
    var profiles = (0...5).map { count in
      var account = count == 0 ? Account() : sample.account
      account.usage = Array(repeating: sample.account.usage[0], count: count)
      if count == 1 { account.usageAsOf = Date().addingTimeInterval(-3600) }
      return Row(
        id: "sample-\(count)", app: sample.app, profile: sample.profile, account: account,
        running: false, hasDesktopApp: count != 1)
    }
    profiles.append(try #require(sampleSections().first { $0.id == "Gemini" }?.rows.first))
    app.sections = [PanelSection(id: "test", icon: nil, rows: profiles)]
    app.selected = profiles[0].id
    let host = app.makeHostingView()
    let panel = PanelWindow(
      contentRect: NSRect(origin: .zero, size: host.fittingSize),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.contentView = host
    app.window = panel
    app.hosting = host
    let frame = panel.frame
    app.anchorTop = frame.maxY
    for row in profiles + profiles.reversed() {
      app.select(row)
      host.layoutSubtreeIfNeeded()
      #expect(host.fittingSize == frame.size)
      #expect(panel.frame == frame)
    }
    panel.orderOut(nil)
  }

  @MainActor @Test func refreshPreservesMenusUntilTheirTargetDisappears() throws {
    let app = Switcher()
    app.sections = sampleSections()
    let id = try #require(app.rows.first?.id)
    app.selected = id
    app.showMenu(.profile(id), index: 0)
    app.updateSections(sampleSections())
    #expect(app.menuTarget == .profile(id) && app.menuIndex == 0)
    app.updateSections([])
    #expect(app.menuTarget == nil && app.menuIndex == nil && app.selected == nil)
    app.settingsShown = true
    app.showMenu(.setting(.theme), index: 1)
    app.updateSections(sampleSections())
    #expect(app.menuTarget == .setting(.theme) && app.menuIndex == 1)
  }

  @MainActor @Test func quittingClosesTheMenuBeforeQuitCanBecomeDelete() throws {
    let app = Switcher()
    app.sections = sampleSections()
    let row = try #require(app.rows.first { $0.running && !$0.profile.isDefault })
    app.frontRow = row.id
    app.selected = row.id
    app.showMenu(.profile(row.id), index: 1)
    let closed = Row(
      id: row.id, app: row.app, profile: row.profile, account: row.account, running: false, hasDesktopApp: true)
    let updated = app.sections.map { section in
      PanelSection(id: section.id, icon: section.icon, rows: section.rows.map { $0.id == row.id ? closed : $0 })
    }
    app.updateSections(updated)
    #expect(app.menuTarget == nil && app.menuIndex == nil)
    #expect(app.frontRow == nil && app.selected == row.id)
  }

  @MainActor @Test func keyboardMovesPreviewWithoutChangingTheFrontWindow() throws {
    let app = Switcher()
    app.sections = sampleSections()
    app.frontRow = app.rows.last?.id
    app.selected = app.frontRow
    func press(_ code: UInt16) throws -> Bool {
      let event = try #require(
        NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil,
          characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code))
      return app.handleKey(event)
    }
    let target = try #require(app.rows.first?.id)
    app.showMenu(.profile(target))
    #expect(try press(125))
    #expect(app.menuIndex == 0)
    #expect(app.selected == app.frontRow)
    #expect(try press(53))
    #expect(app.menuTarget == nil)
    #expect(app.selected == app.frontRow)
    app.selected = app.frontRow
    #expect(try press(125))
    #expect(app.selected == app.rows.first?.id)
    #expect(app.frontRow == app.rows.last?.id)
    #expect(try !press(49))
    app.settingsShown = true
    for setting in SettingMenu.allCases {
      app.showMenu(.setting(setting), index: 0)
      let choices = app.makePanelView().commands
      #expect(choices.count == 3)
      #expect(choices.filter { $0.checked == true }.count == 1)
      #expect(try press(126))
      #expect(app.menuIndex == 2)
      #expect(try press(53))
      #expect(app.menuTarget == nil && app.settingsShown)
    }
    #expect(try !press(36))
    #expect(try !press(125))
    #expect(try press(53))
    #expect(!app.settingsShown)
    #expect(try press(126))
    #expect(app.selected == app.frontRow)
  }

  @MainActor @Test func filteringAndClearingNeverLaunchesOrLosesFront() {
    let app = Switcher()
    app.sections = sampleSections()
    app.frontRow = "Claude Work"
    app.filter("codex work")
    #expect(app.selected == "Codex Work")
    app.filter("nothing here")
    #expect(app.rows.isEmpty && app.selected == nil)
    app.filter("")
    #expect(app.rows.count == 5)
    #expect(app.frontRow == "Claude Work")
  }
}

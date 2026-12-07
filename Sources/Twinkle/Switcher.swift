// The app's delegate: what it keeps, and how it starts. What it does is in the Switcher+ files.

import AppKit
import SwiftUI

/// The panel's window. A borderless window refuses the keyboard unless told otherwise.
final class PanelWindow: NSPanel {
  override var canBecomeKey: Bool { true }
}

final class Switcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var statusItem: NSStatusItem!
  var window: PanelWindow?  // set while the panel is open
  var hosting: NSHostingView<PanelView>?
  var monitors: [Any] = []
  var sections: [PanelSection] = []
  var selected: String?  // the row picked with the keyboard
  var draft: ProfileDraft?  // set while the panel shows the new profile form
  var settingsShown = false  // while the panel shows the settings
  var dropdown: String?  // the id of the setting whose menu is open
  var removal: Removal?  // set while the panel asks whether to delete a profile
  var lastRefresh = Date.distantPast
  var lastClose = Date.distantPast
  var refreshing = false
  var front: (app: TargetApp, profile: Profile)?  // the profile last shown in the menu bar
  var frontProgress: CGFloat = 0  // 0 while idle, 1 while a profile is shown
  var frontAnimation: Timer?

  var frontRow: String?  // the account in front when the panel opened, shown as its card

  var rows: [Row] { listed(sections, front: frontRow).map(\.row) }  // in the panel's order, for the arrow keys

  func applicationDidFinishLaunching(_ notification: Notification) {
    // Positions count from the right edge of the screen, so a large one puts the icon left of the
    // other menu bar icons. Only set once: after that macOS remembers where the user drags it.
    let positionKey = "NSStatusItem Preferred Position Twinkle"
    if UserDefaults.standard.object(forKey: positionKey) == nil {
      UserDefaults.standard.set(10_000, forKey: positionKey)
    }
    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    statusItem.autosaveName = "Twinkle"
    statusItem.button?.image = menuBarIcon()
    statusItem.button?.target = self
    statusItem.button?.action = #selector(toggle)
    statusItem.button?.sendAction(on: [.leftMouseDown])

    // Name the profile of the Claude or Codex window in front, next to the icon.
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(frontAppChanged), name: NSWorkspace.didActivateApplicationNotification, object: nil)
    showFrontProfile()

    // Times follow the Mac's 12- or 24-hour clock, which can change while Twinkle runs.
    NotificationCenter.default.addObserver(
      forName: NSLocale.currentLocaleDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      resetTimeFormats()
      self?.render()
    }

    if shortcutOn { setShortcut { [weak self] in self?.toggle() } }

    // Usage is only shown in the panel, and opening it refreshes anything older than a minute, so
    // this one fetch is just to have something ready for the first time it opens.
    refreshCodexUsage()
  }

  /// Asks Codex for fresh limits off the main thread, then updates the panel if it is open.
  /// Does nothing while that is turned off in the settings.
  func refreshCodexUsage() {
    guard askCodex, !refreshing else { return }
    refreshing = true
    DispatchQueue.global(qos: .utility).async {
      // One lookup for the round, and the profiles asked at the same time: each may take a while.
      let binary = codexBinary()
      let homes = codexHomes
      var results = [[UsageWindow]?](repeating: nil, count: homes.count)
      let lock = NSLock()
      DispatchQueue.concurrentPerform(iterations: homes.count) { index in
        let windows = fetchCodexUsage(home: homes[index], binary: binary)
        lock.lock()
        results[index] = windows
        lock.unlock()
      }
      let fetched = Array(zip(homes, results))
      DispatchQueue.main.async {
        // Asking may have been turned off meanwhile; what it brought is then left out.
        for (home, windows) in fetched where askCodex {
          if let windows { liveCodexUsage[home] = (windows, Date()) }
        }
        self.refreshing = false
        self.lastRefresh = Date()
        self.reload()
        self.showFrontProfile()
      }
    }
  }
}

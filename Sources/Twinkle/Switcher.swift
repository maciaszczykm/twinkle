// The app: the menu bar item, the panel's window and keys, and what its controls do.

import AppKit
import ServiceManagement
import SwiftUI

/// The panel's window. A borderless window refuses the keyboard unless told otherwise.
final class PanelWindow: NSPanel {
  override var canBecomeKey: Bool { true }
}

final class Switcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var statusItem: NSStatusItem!
  private var window: PanelWindow?  // set while the panel is open
  private var hosting: NSHostingView<PanelView>?
  private var monitors: [Any] = []
  private var sections: [PanelSection] = []
  private var selected: String?  // the row picked with the keyboard
  private var draft: ProfileDraft?  // set while the panel shows the new profile form
  private var settingsShown = false  // while the panel shows the settings
  private var removal: Removal?  // set while the panel asks whether to delete a profile
  private var lastRefresh = Date.distantPast
  private var lastClose = Date.distantPast
  private var refreshing = false
  private var front: (app: TargetApp, profile: Profile)?  // the profile last shown in the menu bar
  private var frontProgress: CGFloat = 0  // 0 while idle, 1 while a profile is shown
  private var frontAnimation: Timer?

  private var rows: [Row] { listed(sections).map(\.row) }  // in the panel's order, for the arrow keys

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

    refreshCodexUsage()
    let timer = Timer(timeInterval: 600, repeats: true) { [weak self] _ in self?.refreshCodexUsage() }
    RunLoop.main.add(timer, forMode: .common)
  }

  /// Asks Codex for fresh limits off the main thread, then updates the panel if it is open.
  private func refreshCodexUsage() {
    guard !refreshing else { return }
    refreshing = true
    DispatchQueue.global(qos: .utility).async {
      let fetched = codexHomes.map { ($0, fetchCodexUsage(home: $0)) }
      DispatchQueue.main.async {
        for (home, windows) in fetched {
          if let windows { liveCodexUsage[home] = (windows, Date()) }
        }
        self.refreshing = false
        self.lastRefresh = Date()
        self.reload()
        self.showFrontProfile()
      }
    }
  }

  // MARK: The profile in front

  @objc private func frontAppChanged() {
    showFrontProfile()
  }

  /// Unfolds the app's and the profile's name next to the icon while one of its windows is the
  /// front app, and folds it away otherwise.
  private func showFrontProfile() {
    var active: (app: TargetApp, profile: Profile)?
    if let frontApp = NSWorkspace.shared.frontmostApplication,
      let app = apps.first(where: { $0.bundleID == frontApp.bundleIdentifier }),
      let profile = profiles(of: app).first(where: {
        runningInstance(of: app, profile: $0)?.processIdentifier == frontApp.processIdentifier
      })
    {
      active = (app, profile)
    }
    // The last profile stays in `front` while it animates away.
    if let active { front = active }
    animateFront(to: active == nil ? 0 : 1)
  }

  /// Plays the menu bar item towards idle (0) or a shown profile (1), one frame per tick. The
  /// change is instant when Reduce Motion is on.
  private func animateFront(to target: CGFloat) {
    frontAnimation?.invalidate()
    frontAnimation = nil
    let draw = { [weak self] in
      guard let self else { return }
      self.statusItem.button?.image = menuBarFrame(
        app: self.front?.app, profile: self.front?.profile, progress: self.frontProgress)
    }
    guard frontProgress != target, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      frontProgress = target
      return draw()
    }
    let duration = 0.45
    let rate = 1.0 / 60
    let timer = Timer(timeInterval: rate, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let step = CGFloat(rate / duration)
      self.frontProgress =
        target > self.frontProgress
        ? min(self.frontProgress + step, target) : max(self.frontProgress - step, target)
      draw()
      if self.frontProgress == target {
        timer.invalidate()
        self.frontAnimation = nil
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    frontAnimation = timer
  }

  // MARK: Showing and hiding the panel

  @objc private func toggle() {
    if window != nil { return hide() }
    // A click on the icon while the panel is open may close it first; do not open it again.
    if Date().timeIntervalSince(lastClose) > 0.25 { show() }
  }

  private func show() {
    guard let button = statusItem.button, let anchor = button.window else { return }
    if Date().timeIntervalSince(lastRefresh) > 60 { refreshCodexUsage() }
    sections = loadSections()
    selected = nil
    draft = nil
    settingsShown = false
    removal = nil

    let hosting = NSHostingView(rootView: makePanelView())
    let size = hosting.fittingSize
    let window = PanelWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.level = .popUpMenu
    window.appearance = NSAppearance(named: .darkAqua)
    window.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.delegate = self

    // Under the icon, left edges aligned, and kept on the screen.
    var origin = NSPoint(x: anchor.frame.minX, y: anchor.frame.minY - 5 - size.height)
    if let screen = anchor.screen?.visibleFrame {
      origin.x = max(screen.minX + 8, min(origin.x, screen.maxX - size.width - 8))
    }
    window.setFrame(NSRect(origin: origin, size: size), display: true)
    self.window = window
    self.hosting = hosting
    window.makeKeyAndOrderFront(nil)
    DispatchQueue.main.async { button.highlight(true) }

    // A click anywhere outside the panel closes it. Clicks in other apps only reach a global monitor.
    if let monitor = NSEvent.addGlobalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in self?.hide() })
    {
      monitors.append(monitor)
    }
    if let monitor = NSEvent.addLocalMonitorForEvents(
      matching: [.keyDown],
      handler: { [weak self] event in
        guard let self, event.window === self.window else { return event }
        return self.handleKey(event) ? nil : event
      })
    {
      monitors.append(monitor)
    }
  }

  private func hide() {
    guard let window else { return }
    self.window = nil  // first: closing makes the window give up the keyboard, which calls back here
    hosting = nil
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
    lastClose = Date()
    window.orderOut(nil)
    statusItem.button?.highlight(false)
  }

  func windowDidResignKey(_ notification: Notification) {
    hide()
  }

  /// Closes the panel, then runs `action`.
  private func close(then action: @escaping () -> Void) {
    hide()
    DispatchQueue.main.async(execute: action)
  }

  /// Reads the profiles again and redraws the panel, if it is open.
  private func reload() {
    guard window != nil else { return }
    sections = loadSections()
    if let selected, !rows.contains(where: { $0.id == selected }) { self.selected = nil }
    render()
  }

  /// Redraws the panel, keeping its top left corner in place if its height changes.
  private func render() {
    guard let window, let hosting else { return }
    hosting.rootView = makePanelView()
    let size = hosting.fittingSize
    if size != window.frame.size {
      window.setFrame(
        NSRect(x: window.frame.minX, y: window.frame.maxY - size.height, width: size.width, height: size.height),
        display: true)
      window.invalidateShadow()
    }
  }

  private func makePanelView() -> PanelView {
    PanelView(
      sections: sections,
      actions: PanelActions(
        open: { [weak self] row in self?.open(row) },
        quitInstance: { [weak self] row in self?.quitInstance(row) },
        toggleFavourite: { [weak self] row in self?.toggleFavourite(row) },
        delete: { [weak self] row in self?.askToDelete(row) },
        newProfile: { [weak self] in self?.toggleDraft() },
        toggleDraftApp: { [weak self] app in self?.toggleDraftApp(app) },
        createProfile: { [weak self] in self?.createProfile() },
        showSettings: { [weak self] in self?.showSettings() },
        toggleLogos: { [weak self] in self?.toggleLogos() },
        toggleLogin: { [weak self] in self?.toggleLogin() },
        setLanguage: { [weak self] language in self?.setLanguage(language) },
        confirmRemoval: { [weak self] in self?.deleteProfile() },
        cancelRemoval: { [weak self] in self?.cancelRemoval() },
        quit: { NSApp.terminate(nil) }),
      selected: selected, draft: draft, settings: settingsShown ? PanelSettings() : nil, removal: removal)
  }

  /// The panel's keys: arrows to move, return to open, ⌘N for a new
  /// profile, escape to close. Returns whether the key was used.
  private func handleKey(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    if removal != nil {
      // Only escape, to cancel: deleting takes a click, so that no stray key does it.
      if event.keyCode == 53 { cancelRemoval() }
      if command, event.charactersIgnoringModifiers == "q" { NSApp.terminate(nil) }
      return true
    }
    if draft != nil { return handleDraftKey(event) }
    let rows = self.rows
    switch event.keyCode {
    case 53:  // escape puts the settings away first, then the panel
      if settingsShown { showSettings() } else { hide() }
    case 125, 126:  // down, up
      guard !rows.isEmpty else { return true }
      let down = event.keyCode == 125
      if let current = rows.firstIndex(where: { $0.id == selected }) {
        selected = rows[(current + (down ? 1 : rows.count - 1)) % rows.count].id
      } else {
        selected = (down ? rows.first : rows.last)?.id
      }
      render()
    case 36, 76:  // return, enter
      if let row = rows.first(where: { $0.id == selected }) { open(row) }
    default:
      let key = event.charactersIgnoringModifiers ?? ""
      if command, key == "n" {
        toggleDraft()
      } else if command, key == "," {
        showSettings()
      } else if command, key == "q" {
        NSApp.terminate(nil)
      } else {
        return false
      }
    }
    return true
  }

  // MARK: Actions

  private func open(_ row: Row) {
    guard row.hasDesktopApp else { return }
    close { Twinkle.open(row.app, profile: row.profile) }
  }

  /// Adds the account to the favourites, or takes it out, and reorders the panel.
  private func toggleFavourite(_ row: Row) {
    var starred = favourites
    if let index = starred.firstIndex(of: row.id) { starred.remove(at: index) } else { starred.append(row.id) }
    UserDefaults.standard.set(starred, forKey: favouritesKey)
    render()
  }

  private func quitInstance(_ row: Row) {
    runningInstance(of: row.app, profile: row.profile)?.terminate()
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.reload() }
  }

  /// Shows the settings in the panel, or puts them away. They take the new profile form's place.
  private func showSettings() {
    settingsShown = draft != nil || removal != nil || !settingsShown
    draft = nil
    removal = nil
    render()
  }

  /// The keys while the new profile form is shown: typing goes to the name, return creates the
  /// profile, escape puts the form away. Every key is used, so none reaches the rows.
  private func handleDraftKey(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    let key = event.charactersIgnoringModifiers ?? ""
    switch event.keyCode {
    case 53:  // escape
      toggleDraft()
    case 36, 76:  // return, enter
      createProfile()
    case 51, 117:  // delete, forward delete
      if command { draft?.name = "" } else if draft?.name.isEmpty == false { draft?.name.removeLast() }
      draft?.failure = nil
      render()
    default:
      if command, key == "q" {
        NSApp.terminate(nil)
      } else if command, key == "n" {
        toggleDraft()
      } else if command, key == "v" {
        draft?.type(NSPasteboard.general.string(forType: .string) ?? "")
        render()
      } else if !command, !event.modifierFlags.contains(.control) {
        draft?.type(event.characters ?? "")
        render()
      }
    }
    return true
  }

  /// Shows the new profile form in the panel, or puts it away.
  private func toggleDraft() {
    draft = draft == nil ? ProfileDraft() : nil
    settingsShown = false
    removal = nil
    selected = nil
    render()
  }

  private func toggleDraftApp(_ app: TargetApp) {
    guard var draft else { return }
    if let index = draft.apps.firstIndex(of: app.name) {
      draft.apps.remove(at: index)
    } else {
      draft.apps.append(app.name)
    }
    draft.failure = nil
    self.draft = draft
    render()
  }

  /// Creates the folders of the profile being named, then shows it in the list, picked.
  private func createProfile() {
    guard let draft, draft.ready else { return }
    let created = draft.missing
    do {
      for app in created {
        let new = profile(named: draft.name, of: app)
        for directory in [new.configDir, new.dataDir] {
          try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        }
      }
    } catch {
      self.draft?.failure = error.localizedDescription
      return render()
    }
    self.draft = nil
    sections = loadSections()
    selected = created.first.map { "\($0.name) \(draft.title)" }
    render()
  }

  /// Asks in the panel whether to delete a profile, with its row picked. The default profile is never deleted.
  private func askToDelete(_ row: Row) {
    guard !row.profile.isDefault else { return }
    removal = Removal(row)
    draft = nil
    settingsShown = false
    selected = row.id
    render()
  }

  private func cancelRemoval() {
    removal = nil
    selected = nil
    render()
  }

  /// Moves the folders of the profile asked about to the Trash.
  private func deleteProfile() {
    guard let asked = removal else { return }
    let current = Removal(asked.row)  // it may have been opened since
    guard !current.running else {
      removal = current
      return render()
    }
    do {
      for folder in current.folders {
        try FileManager.default.trashItem(at: URL(fileURLWithPath: folder), resultingItemURL: nil)
      }
      liveCodexUsage[asked.row.profile.configDir] = nil
    } catch {
      removal?.failure = error.localizedDescription
      return render()
    }
    removal = nil
    selected = nil
    reload()
  }

  private func fail(_ message: String) {
    let alert = NSAlert()
    alert.messageText = message
    alert.runModal()
  }

  /// Changes the interface's language at once: nil follows the Mac again.
  private func setLanguage(_ language: String?) {
    UserDefaults.standard.set(language, forKey: languageKey)
    polish = currentLanguage() == "pl"
    dayAndTime.locale = Locale(identifier: polish ? "pl_PL" : "en_GB")
    render()
    showFrontProfile()  // the menu bar names the default profile in the language too
  }

  /// Switches the panel between the apps' logos and their names.
  @objc private func toggleLogos() {
    UserDefaults.standard.set(!showLogos, forKey: showLogosKey)
    render()
  }

  @objc private func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled { try service.unregister() } else { try service.register() }
    } catch {
      NSAlert(error: error).runModal()
    }
    render()
  }
}

//   twinkle <profile> <command> [<argument>...]   run a command as a profile, such as: twinkle work claude
//   twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
//   twinkle profiles                              list the profiles
//   twinkle shell-init                            zsh completion, for eval "$(twinkle shell-init)" in zshrc

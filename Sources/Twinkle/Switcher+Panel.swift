// Showing, hiding and redrawing the panel.

import AppKit
import SwiftUI

/// Watches for apps starting and quitting while the panel is open. File-level because an
/// extension cannot hold stored properties.
private var workspaceObservers: [NSObjectProtocol] = []

/// Menu bar windows can sit outside the usable desktop, particularly when the bar hides
/// or a display changes. Calculate both coordinates in the destination screen's space.
struct PanelAnchor {
  let left: CGFloat
  let top: CGFloat
  let bounds: NSRect

  init(item: NSRect, visible: NSRect) {
    bounds = visible.insetBy(dx: 8, dy: 5)
    left = item.minX
    top = item.minY >= visible.midY ? min(bounds.maxY, item.minY - 5) : bounds.maxY
  }

  func frame(for size: NSSize) -> NSRect {
    let x = max(bounds.minX, min(left, bounds.maxX - size.width))
    let y = min(bounds.maxY, max(top, bounds.minY + size.height)) - size.height
    return NSRect(origin: NSPoint(x: x, y: y), size: size)
  }
}

extension Switcher {
  @objc func toggle() {
    if window != nil { return hide() }
    // A click on the icon while the panel is open may close it first; do not open it again.
    if Date().timeIntervalSince(lastClose) > 0.25 { show() }
  }

  private func expireReadings() {
    let now = Date()
    liveCodexUsage = liveCodexUsage.filter { !$0.value.windows.contains { ($0.resetsAt ?? .distantFuture) <= now } }
  }

  func makeHostingView() -> NSHostingView<PanelView> {
    // Keep SwiftUI's size negotiation enabled so fittingSize survives root view replacements.
    let hosting = NSHostingView(rootView: makePanelView())
    hosting.wantsLayer = true
    hosting.layer?.cornerRadius = 18
    hosting.layer?.masksToBounds = true
    return hosting
  }

  func show() {
    guard let button = statusItem.button, let anchor = button.window else { return }
    // A cached window must never continue to show pre-reset usage after reopening.
    expireReadings()
    if Date().timeIntervalSince(lastRefresh) > 60 { refreshCodexUsage() }
    sections = loadSections()
    // Inspecting a profile must not change which window is marked as frontmost.
    frontRow = frontProfile().map { rowID($0.app, $0.profile) }
    selected = frontRow ?? listed(sections).first?.row.id
    menuTarget = nil
    menuIndex = nil
    query = ""
    launchFailure = nil
    guard let screen = anchor.screen ?? NSScreen.main else { return }
    let position = PanelAnchor(item: anchor.frame, visible: screen.visibleFrame)
    panelAnchor = position
    anchorTop = position.top
    panelHeight = anchorTop - screen.visibleFrame.minY - 12
    clock = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
      guard let self, self.window != nil else { return }
      if self.settingsShown || self.draft != nil || self.removal != nil { return }
      let expired = self.sections.contains { section in
        section.rows.contains { row in row.account.usage.contains { ($0.resetsAt ?? .distantFuture) <= Date() } }
      }
      if expired {
        self.expireReadings()
        self.reload()
      } else {
        self.render()
      }
    }
    clock?.tolerance = 4
    draft = nil
    settingsShown = false
    removal = nil

    let hosting = makeHostingView()
    let size = hosting.fittingSize
    let window = PanelWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    window.appearance = PanelTheme.saved().appearance
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = true
    window.level = .popUpMenu
    window.collectionBehavior = [.transient, .ignoresCycle, .fullScreenAuxiliary]
    window.isReleasedWhenClosed = false
    window.contentView = hosting
    window.delegate = self

    let settles = panelMoves
    let frame = position.frame(for: size)
    window.setFrame(frame, display: true)
    window.alphaValue = settles ? 0 : 1
    self.window = window
    self.hosting = hosting
    window.makeKeyAndOrderFront(nil)
    if settles {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.2
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        window.animator().alphaValue = 1
      }
    }
    DispatchQueue.main.async { [weak self] in if self?.window === window { button.highlight(true) } }

    // Rows show whether an app is running, so redraw when one of ours starts or quits, wherever it happened.
    let center = NSWorkspace.shared.notificationCenter
    workspaceObservers.forEach(center.removeObserver)
    workspaceObservers = [
      NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
    ]
    .map { name in
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
        let started = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        if let id = started?.bundleIdentifier, apps.contains(where: { $0.bundleID == id }) { self?.reload() }
      }
    }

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

  func hide() {
    guard let window else { return }
    self.window = nil  // first: closing makes the window give up the keyboard, which calls back here
    clock?.invalidate()
    clock = nil
    hosting = nil
    panelAnchor = nil
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
    workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    workspaceObservers = []
    lastClose = Date()
    window.orderOut(nil)
    statusItem.button?.highlight(false)
  }

  func windowDidChangeScreen(_ notification: Notification) {
    guard let window, notification.object as? NSWindow === window, let screen = window.screen,
      let item = statusItem?.button?.window, let previous = panelAnchor,
      !NSScreen.screens.contains(where: { $0.visibleFrame.insetBy(dx: 8, dy: 5) == previous.bounds })
    else { return }
    let position = PanelAnchor(item: item.frame, visible: screen.visibleFrame)
    panelAnchor = position
    anchorTop = position.top
    panelHeight = anchorTop - screen.visibleFrame.minY - 12
    render()
  }

  func windowDidResignKey(_ notification: Notification) {
    hide()
  }

  /// Closes the panel, then runs `action`.
  func close(then action: @escaping () -> Void) {
    hide()
    DispatchQueue.main.async(execute: action)
  }

  /// Reads the profiles again and redraws the panel, if it is open.
  func reload() {
    guard window != nil else { return }
    updateSections(loadSections())
    render()
  }

  private var menuRow: Row? {
    switch menuTarget {
    case .header:
      let visible = rows
      return visible.count == 1 && query.isEmpty ? visible.first : nil
    case .profile(let id):
      let visible = rows
      guard visible.count > 1 || !query.isEmpty else { return nil }
      return visible.first { $0.id == id }
    default: return nil
    }
  }

  func updateSections(_ updated: [PanelSection]) {
    let previous = menuRow
    sections = updated
    if let frontRow, !sections.contains(where: { $0.rows.contains { $0.id == frontRow && $0.running } }) {
      self.frontRow = nil
    }
    if sections.reduce(0, { $0 + $1.rows.count }) <= 6 { query = "" }
    // Keep an open menu across usage updates, but never replace Quit with Delete under the pointer.
    switch menuTarget {
    case .header, .profile:
      let next = menuRow
      if next == nil || previous?.id != next?.id || previous?.running != next?.running {
        menuTarget = nil
        menuIndex = nil
      }
    default: break
    }
    if !rows.contains(where: { $0.id == selected }) {
      self.selected = rows.first { $0.id == frontRow }?.id ?? rows.first?.id
      launchFailure = nil
    }
  }

  /// Redraws the panel, keeping its top left corner in place if its height changes.
  func render() {
    guard let window, let hosting else { return }
    let next = makePanelView()
    let enteringForm = next.page == "new" && hosting.rootView.page != next.page
    let left = window.frame.minX
    // Commit the new bounds and content together. Only the inner page animates.
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    hosting.rootView = next
    let size = hosting.fittingSize
    positionPanel(window, size: size, left: left)
    hosting.layoutSubtreeIfNeeded()
    CATransaction.commit()

    // The field editor takes focus on the next run loop, after SwiftUI's first layout.
    if enteringForm {
      DispatchQueue.main.async { [weak self, weak window] in
        guard let self, let window, self.window === window, self.draft != nil, let hosting = self.hosting else {
          return
        }
        self.positionPanel(window, size: hosting.fittingSize, left: left)
      }
    }
  }

  private func positionPanel(_ window: PanelWindow, size: NSSize, left: CGFloat) {
    let frame: NSRect
    if let anchor = panelAnchor {
      frame = anchor.frame(for: size)
    } else {
      frame = NSRect(x: left, y: anchorTop - size.height, width: size.width, height: size.height)
    }
    if frame != window.frame {
      window.setFrame(frame, display: false)
      window.invalidateShadow()
    }
  }

  func showMenu(_ target: MenuTarget?, index: Int? = nil) {
    menuTarget = target
    menuIndex = index
    render()
  }

  func makePanelView() -> PanelView {
    PanelView(
      sections: sections,
      actions: PanelActions(
        menu: { [weak self] in self?.showMenu($0, index: $1) },
        preview: { [weak self] row in self?.select(row) },
        back: { [weak self] in self?.back() },
        filter: { [weak self] text in self?.filter(text) },
        editName: { [weak self] text in self?.editName(text) },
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
        toggleShortcut: { [weak self] in self?.toggleShortcut() },
        toggleAskCodex: { [weak self] in self?.toggleAskCodex() },
        setMenuBarProfile: { [weak self] setting in self?.setMenuBarProfile(setting) },
        setTheme: { [weak self] theme in self?.setTheme(theme) },
        setLanguage: { [weak self] language in self?.setLanguage(language) },
        confirmRemoval: { [weak self] in self?.deleteProfile() },
        quit: { NSApp.terminate(nil) }),
      menuTarget: menuTarget, menuIndex: menuIndex, front: frontRow, selected: selected, draft: draft,
      settings: settingsShown ? PanelSettings(conflict: conflict) : nil,
      removal: removal, query: query, refreshing: refreshing, failure: launchFailure,
      availableHeight: panelHeight)
  }
}

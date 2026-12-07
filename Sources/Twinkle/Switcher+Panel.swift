// Showing, hiding and redrawing the panel.

import AppKit
import SwiftUI

/// Watches for apps starting and quitting while the panel is open. File-level because an
/// extension cannot hold stored properties.
private var workspaceObservers: [NSObjectProtocol] = []

extension Switcher {
  @objc func toggle() {
    if window != nil { return hide() }
    // A click on the icon while the panel is open may close it first; do not open it again.
    if Date().timeIntervalSince(lastClose) > 0.25 { show() }
  }

  func show() {
    guard let button = statusItem.button, let anchor = button.window else { return }
    if Date().timeIntervalSince(lastRefresh) > 60 { refreshCodexUsage() }
    sections = loadSections()
    // Read once: the card stays put while the panel is open, whatever comes to the front meanwhile.
    frontRow = frontProfile().map { rowID($0.app, $0.profile) }
    selected = nil
    draft = nil
    settingsShown = false
    dropdown = nil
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
    // The panel fades in while it settles down into place.
    let settles = panelMoves
    let frame = NSRect(origin: origin, size: size)
    window.setFrame(settles ? frame.offsetBy(dx: 0, dy: 6) : frame, display: true)
    window.alphaValue = settles ? 0 : 1
    self.window = window
    self.hosting = hosting
    window.makeKeyAndOrderFront(nil)
    if settles {
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.2
        context.timingFunction = CAMediaTimingFunction(name: .easeOut)
        window.animator().alphaValue = 1
        window.animator().setFrame(frame, display: true)
      }
    }
    DispatchQueue.main.async { button.highlight(true) }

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
    hosting = nil
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
    workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
    workspaceObservers = []
    lastClose = Date()
    window.orderOut(nil)
    statusItem.button?.highlight(false)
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
    sections = loadSections()
    if let selected, !rows.contains(where: { $0.id == selected }) { self.selected = nil }
    render()
  }

  /// Redraws the panel, keeping its top left corner in place if its height changes.
  func render() {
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

  func makePanelView() -> PanelView {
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
        toggleShortcut: { [weak self] in self?.toggleShortcut() },
        toggleAskCodex: { [weak self] in self?.toggleAskCodex() },
        setMenuBarProfile: { [weak self] setting in self?.setMenuBarProfile(setting) },
        openDropdown: { [weak self] id in self?.openDropdown(id) },
        setLanguage: { [weak self] language in self?.setLanguage(language) },
        confirmRemoval: { [weak self] in self?.deleteProfile() },
        cancelRemoval: { [weak self] in self?.cancelRemoval() },
        quit: { NSApp.terminate(nil) }),
      front: frontRow, selected: selected, draft: draft,
      settings: settingsShown ? PanelSettings(dropdown: dropdown) : nil,
      removal: removal)
  }
}

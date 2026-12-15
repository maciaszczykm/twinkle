// What the panel's controls do.

import AppKit
import ServiceManagement

extension Switcher {
  func select(_ row: Row) {
    selected = row.id
    window?.makeFirstResponder(nil)
    render()
  }
  func back() {
    draft = nil
    removal = nil
    settingsShown = false
    launchFailure = nil
    render()
  }
  func filter(_ text: String) {
    query = text
    let matches = rows
    if !matches.contains(where: { $0.id == selected }) {
      selected = matches.first { $0.id == frontRow }?.id ?? matches.first?.id
    }
    render()
  }
  func editName(_ text: String) {
    draft?.name = ""
    draft?.type(text)
    render()
  }
  func open(_ row: Row) {
    guard row.hasDesktopApp else { return }
    // A launch that fails is told to the user here; from the command line it goes to standard error.
    reportLaunchFailure = { [weak self] app, profile, error in
      let id = rowID(app, profile)
      DispatchQueue.main.async {
        guard let self else { return }
        if let window = self.window,
          self.draft != nil || self.removal != nil || self.settingsShown || self.menuTarget != nil
        {
          NSAlert(error: error).beginSheetModal(for: window)
          return
        }
        if self.window == nil { self.show() }
        self.query = ""
        self.settingsShown = false
        self.selected = id
        self.launchFailure = error.localizedDescription
        self.render()
      }
    }
    close { Twinkle.open(row.app, profile: row.profile) }
  }

  /// Adds the account to the favourites, or takes it out, and reorders the panel.
  func toggleFavourite(_ row: Row) {
    var starred = favourites
    if let index = starred.firstIndex(of: row.id) { starred.remove(at: index) } else { starred.append(row.id) }
    UserDefaults.standard.set(starred, forKey: favouritesKey)
    render()
  }

  func quitInstance(_ row: Row) {
    // The panel is redrawn when the app has quit: show() watches for that.
    runningInstance(of: row.app, profile: row.profile)?.terminate()
  }

  /// Shows the settings in the panel, or puts them away. They take the new profile form's place.
  func showSettings() {
    launchFailure = nil
    settingsShown = draft != nil || removal != nil || !settingsShown
    draft = nil
    removal = nil
    render()
  }

  /// Shows the new profile form in the panel, or puts it away.
  func toggleDraft() {
    launchFailure = nil
    draft = draft == nil ? ProfileDraft() : nil
    settingsShown = false
    removal = nil
    render()
  }

  func toggleDraftApp(_ app: TargetApp) {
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
  func createProfile() {
    guard let draft, draft.ready else { return }
    let created = draft.missing
    do {
      for app in created {
        try createFolders(of: profile(named: draft.name, of: app))
      }
    } catch {
      self.draft?.failure = error.localizedDescription
      return render()
    }
    self.draft = nil
    sections = loadSections()
    query = ""
    selected = created.first.map { "\($0.name) \(draft.title)" }
    render()
  }

  /// Asks in the panel whether to delete a profile, with its row picked. The default profile is never deleted.
  func askToDelete(_ row: Row) {
    guard !row.profile.isDefault else { return }
    removal = Removal(row)
    draft = nil
    settingsShown = false
    selected = row.id
    render()
  }

  /// Moves the folders of the profile asked about to the Trash.
  func deleteProfile() {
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
    query = ""
    selected = nil
    reload()
  }

  /// Changes the interface's language at once: nil follows the Mac again.
  func setLanguage(_ language: String?) {
    UserDefaults.standard.set(language, forKey: languageKey)
    polish = currentLanguage() == "pl"
    resetTimeFormats()
    render()
    showFrontProfile()  // the menu bar names the default profile in the language too
  }

  /// Switches the panel between the apps' logos and their names.
  @objc func toggleLogos() {
    UserDefaults.standard.set(!showLogos, forKey: showLogosKey)
    reload()
  }

  /// Turns ⌃⌥T on or off. If another app holds those keys, it stays off and says so.
  func toggleShortcut() {
    conflict = false
    let on = !shortcutOn
    if on && !setShortcut({ [weak self] in self?.toggle() }) {
      setShortcut(nil)
      conflict = true
      return render()
    }
    if !on { setShortcut(nil) }
    UserDefaults.standard.set(on, forKey: shortcutKey)
    render()
  }

  /// Starts or stops asking Codex for limits. Turned off, the limits asked so far are dropped, so
  /// that what shows comes from Codex's own logs.
  func toggleAskCodex() {
    UserDefaults.standard.set(!askCodex, forKey: askCodexKey)
    if askCodex {
      refreshCodexUsage()
    } else {
      liveCodexUsage = [:]
      reload()
    }
    render()
  }

  func setTheme(_ theme: PanelTheme, defaults: UserDefaults = .standard) {
    defaults.set(theme.rawValue, forKey: PanelTheme.key)
    window?.appearance = theme.appearance
    render()
  }

  func setMenuBarProfile(_ setting: MenuBarProfile) {
    UserDefaults.standard.set(setting.rawValue, forKey: menuBarProfileKey)
    showFrontProfile()
    render()
  }

  @objc func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled { try service.unregister() } else { try service.register() }
    } catch {
      NSAlert(error: error).runModal()
    }
    render()
  }
}

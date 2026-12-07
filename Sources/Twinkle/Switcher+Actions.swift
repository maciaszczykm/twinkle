// What the panel's controls do.

import AppKit
import ServiceManagement

extension Switcher {
  func open(_ row: Row) {
    guard row.hasDesktopApp else { return }
    // A launch that fails is told to the user here; from the command line it goes to standard error.
    reportLaunchFailure = { app, _, error in
      DispatchQueue.main.async {
        let alert = NSAlert()
        alert.messageText =
          polish ? "Nie udało się otworzyć aplikacji \(app.name)." : "\(app.name) could not be opened."
        alert.informativeText = error.localizedDescription
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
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
    settingsShown = draft != nil || removal != nil || !settingsShown
    dropdown = nil
    draft = nil
    removal = nil
    render()
  }

  /// Shows the new profile form in the panel, or puts it away.
  func toggleDraft() {
    draft = draft == nil ? ProfileDraft() : nil
    settingsShown = false
    removal = nil
    selected = nil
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

  func cancelRemoval() {
    removal = nil
    selected = nil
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
    render()
  }

  /// Turns ⌃⌥T on or off. If another app holds those keys, it stays off and says so.
  func toggleShortcut() {
    let on = !shortcutOn
    if on && !setShortcut({ [weak self] in self?.toggle() }) {
      setShortcut(nil)
      let alert = NSAlert()
      alert.messageText =
        polish
        ? "Nie udało się włączyć skrótu \(shortcutTitle)." : "The \(shortcutTitle) shortcut could not be turned on."
      alert.informativeText = tr("Another app may be using it.")
      NSApp.activate(ignoringOtherApps: true)
      alert.runModal()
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

  /// Opens the menu of a setting, by its id, or puts it away with nil.
  func openDropdown(_ id: String?) {
    dropdown = id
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

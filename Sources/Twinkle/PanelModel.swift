// What the panel shows and keeps: rows, favourites, settings, and the things being created or deleted.

import AppKit
import ServiceManagement

/// Whether the panel shows installed apps by their icons or by their names. Names are the
/// default: the logos are trademarks, shown only if the user asks. The menu bar shows only profile names.
let showLogosKey = "ShowAppLogos"

var showLogosOverride: Bool?  // set by the snapshot commands

var showLogos: Bool { showLogosOverride ?? UserDefaults.standard.bool(forKey: showLogosKey) }

/// Whether Twinkle asks the user's own `codex` for each profile's limits, which has Codex contact
/// OpenAI. On unless turned off; while off, Codex limits come only from what its sessions logged.
let askCodexKey = "AskCodexForLimits"

var askCodex: Bool { UserDefaults.standard.object(forKey: askCodexKey) as? Bool ?? true }

/// Only the panel overrides appearance. The status item always follows the menu bar.
enum PanelTheme: String, CaseIterable {
  case system, light, dark

  static let key = "PanelTheme"

  static func saved(in defaults: UserDefaults = .standard) -> PanelTheme {
    defaults.string(forKey: key).flatMap(PanelTheme.init(rawValue:)) ?? .system
  }

  var appearance: NSAppearance? {
    switch self {
    case .system: nil
    case .light: NSAppearance(named: .aqua)
    case .dark: NSAppearance(named: .darkAqua)
    }
  }
}

/// Which profiles the menu bar item names when their window is in front.
enum MenuBarProfile: String, CaseIterable {
  case always, notDefault, never
}

let menuBarProfileKey = "MenuBarProfile"

var menuBarProfile: MenuBarProfile {
  UserDefaults.standard.string(forKey: menuBarProfileKey).flatMap(MenuBarProfile.init(rawValue:)) ?? .always
}

/// Whether the menu bar item names `profile` while its window is in front.
func namedInMenuBar(_ profile: Profile, setting: MenuBarProfile = menuBarProfile) -> Bool {
  switch setting {
  case .always: true
  case .notDefault: !profile.isDefault
  case .never: false
  }
}

struct Row: Identifiable {
  let id: String
  let app: TargetApp
  let profile: Profile
  let account: Account
  let running: Bool
  let hasDesktopApp: Bool
}

struct PanelSection: Identifiable {
  let id: String
  let icon: NSImage?
  let rows: [Row]
}

extension Array where Element == PanelSection {
  var canCreateProfiles: Bool { contains { $0.rows.first?.app.configEnv != nil } }
}

/// An app's icon drawn into a plain bitmap. The system's layered icon washes out the colours of
/// everything rendered next to it.
func flatIcon(forFile path: String) -> NSImage? {
  let pixels = 128
  guard
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
  else { return nil }
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  NSWorkspace.shared.icon(forFile: path).draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
  NSGraphicsContext.restoreGraphicsState()
  let image = NSImage(size: NSSize(width: 16, height: 16))
  image.addRepresentation(bitmap)
  return image
}

/// Flattened icons by the path of the app they belong to: drawing one is slow, and the panel
/// asks for them each time it opens. Main thread only.
var flatIcons: [String: NSImage?] = [:]

func cachedFlatIcon(forFile path: String) -> NSImage? {
  if let cached = flatIcons[path] { return cached }
  let icon = flatIcon(forFile: path)
  flatIcons[path] = icon
  return icon
}

/// What a row is known by, such as "Claude Work": favourites are kept by it.
func rowID(_ app: TargetApp, _ profile: Profile) -> String { "\(app.name) \(profile.name.capitalized)" }

func loadSections() -> [PanelSection] {
  apps.compactMap { app in
    let url = desktopApp(of: app)
    guard url != nil || commandLineTool(of: app) != nil else { return nil }
    return PanelSection(
      id: app.name, icon: showLogos ? url.flatMap { cachedFlatIcon(forFile: $0.path) } : nil,
      rows: profiles(of: app).map { profile in
        let account =
          switch app.kind {
          case .claude:
            // Claude Code keeps the default profile's account file next to ~/.claude, not inside it.
            claudeAccount(
              configFile: profile.isDefault ? "\(home)/.claude.json" : "\(profile.configDir)/.claude.json",
              dataDir: profile.dataDir)
          case .codex: codexAccount(home: profile.configDir)
          case .gemini: Account()
          }
        return Row(
          id: rowID(app, profile), app: app, profile: profile, account: account,
          running: runningInstance(of: app, profile: profile) != nil, hasDesktopApp: url != nil)
      })
  }
}

/// Whether the Mac writes times with a 24-hour clock, as set in System Settings.
func macUses24Hours(_ locale: Locale = .autoupdatingCurrent) -> Bool {
  [.zeroToTwentyThree, .oneToTwentyFour].contains(locale.hourCycle)
}

/// Writes times in the interface's language, on the Mac's clock: "Mon 14:05" or "Mon 2:05 pm",
/// or the time alone without `day`.
func timeFormatter(day: Bool, inPolish: Bool, hours24: Bool) -> DateFormatter {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: inPolish ? "pl_PL" : "en_GB")
  formatter.dateFormat = (day ? "EEE " : "") + (hours24 ? "HH:mm" : "h:mm a")
  return formatter
}

var dayAndTime = timeFormatter(day: true, inPolish: polish, hours24: macUses24Hours())
var timeOnly = timeFormatter(day: false, inPolish: polish, hours24: macUses24Hours())

/// Makes the time formats again, after the language or the Mac's clock has changed.
func resetTimeFormats() {
  dayAndTime = timeFormatter(day: true, inPolish: polish, hours24: macUses24Hours())
  timeOnly = timeFormatter(day: false, inPolish: polish, hours24: macUses24Hours())
}

/// Pins move accounts up within their group. Kept by row id, such as "Claude Work".
let favouritesKey = "Favourites"

var favouritesOverride: [String]?  // set by the snapshot command

var favourites: [String] {
  favouritesOverride ?? UserDefaults.standard.stringArray(forKey: favouritesKey) ?? []
}

/// Keep keyboard and pointer targets stable when another window takes focus.
func listed(_ sections: [PanelSection], starred: [String] = favourites, query: String = "") -> [(
  row: Row, icon: NSImage?
)] {
  let all = sections.flatMap { section in section.rows.map { (row: $0, icon: section.icon) } }
  let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
  return all.filter { entry in
    let row = entry.row
    return needle.isEmpty
      || [row.app.name, row.profile.title, row.account.email ?? ""].joined(separator: " ")
        .localizedCaseInsensitiveContains(needle)
  }.sorted { a, b in
    if a.row.profile.isDefault != b.row.profile.isDefault { return a.row.profile.isDefault }
    return starred.contains(a.row.id) && !starred.contains(b.row.id)
  }
}

/// Which usage columns the rows get: the short limit's, such as 5 hours, and the week's.
struct UsageColumns: Equatable {
  var short = true
  var week = true

  /// The width they take in a row, with the gap between them.
  static let shortWidth: CGFloat = 43
  static let weekWidth: CGFloat = 54
  var width: CGFloat { (short ? Self.shortWidth : 0) + (week ? Self.weekWidth : 0) }
}

/// A column is shown only when some row has that limit, so that none stands empty in every row.
func usageColumns(_ rows: [Row]) -> UsageColumns {
  let windows = rows.flatMap(\.account.overallUsage)
  return UsageColumns(short: windows.contains { !$0.isWeek }, week: windows.contains(where: \.isWeek))
}

/// A profile being created in the panel: the name typed so far and the apps it is for.
struct ProfileDraft {
  var name = ""
  var apps: [String] = profileApps.filter(isAvailable).map(\.name)  // by name
  var failure: String? = nil  // why creating it went wrong

  var sample = false
  var available: [TargetApp] { sample ? profileApps : profileApps.filter(isAvailable) }
  var title: String { name.capitalized }
  var chosen: [TargetApp] { available.filter { apps.contains($0.name) } }

  /// The apps among those chosen that do not have this profile yet.
  var missing: [TargetApp] {
    chosen.filter { app in sample ? name != "work" : !profiles(of: app).contains { $0.name == name } }
  }

  /// What stops the profile from being created, once something is typed.
  var problem: String? {
    if let failure { return failure }
    if name.isEmpty { return nil }
    if isReservedProfileName(name) {
      return polish ? "Nazwa \(title) jest zastrzeżona. Wybierz inną" : "\(title) is reserved. Pick another name"
    }
    // A hyphen can be typed in the middle of a name, so it is only refused while it is the last character.
    if name.hasSuffix("-") || !isValidProfileName(name) { return tr("A name cannot end with a hyphen") }
    if chosen.isEmpty { return tr("Choose at least one app") }
    if missing.isEmpty { return polish ? "Profil \(title) już istnieje" : "\(title) already exists" }
    return nil
  }

  var ready: Bool { !name.isEmpty && problem == nil }

  /// Adds typed or pasted text, keeping only what a profile's name may hold:
  /// lowercase letters, numbers and hyphens, starting with a letter.
  mutating func type(_ text: String) {
    for typed in text.lowercased() {
      let character: Character = typed == " " || typed == "_" ? "-" : typed
      guard name.count < 32, character.isASCII else { continue }
      if character.isLetter || (!name.isEmpty && (character.isNumber || character == "-")) { name.append(character) }
    }
    failure = nil
  }
}

/// What the panel's controls do; the menu bar item supplies these.
struct PanelActions {
  var menu: (MenuTarget?, Int?) -> Void = { _, _ in }
  var preview: (Row) -> Void = { _ in }
  var back: () -> Void = {}
  var filter: (String) -> Void = { _ in }
  var editName: (String) -> Void = { _ in }
  var open: (Row) -> Void = { _ in }
  var quitInstance: (Row) -> Void = { _ in }
  var toggleFavourite: (Row) -> Void = { _ in }
  var delete: (Row) -> Void = { _ in }
  var newProfile: () -> Void = {}  // shows the form, or hides it
  var toggleDraftApp: (TargetApp) -> Void = { _ in }
  var createProfile: () -> Void = {}
  var showSettings: () -> Void = {}  // shows the settings, or hides them
  var toggleLogos: () -> Void = {}
  var toggleLogin: () -> Void = {}
  var toggleShortcut: () -> Void = {}
  var toggleAskCodex: () -> Void = {}
  var setMenuBarProfile: (MenuBarProfile) -> Void = { _ in }
  var setTheme: (PanelTheme) -> Void = { _ in }
  var setLanguage: (String?) -> Void = { _ in }
  var confirmRemoval: () -> Void = {}
  var quit: () -> Void = {}
}

/// A profile about to be deleted, while the panel asks whether to.
struct Removal {
  let row: Row
  var running = false  // it cannot be deleted while its app is open
  var folders: [String] = []  // what goes to the Trash
  var failure: String? = nil  // why moving them went wrong

  init(_ row: Row, sample: Bool = false) {
    self.row = row
    if sample { folders = [row.profile.configDir, row.profile.dataDir]; running = row.running; return }
    running = runningInstance(of: row.app, profile: row.profile) != nil
    folders = [row.profile.configDir, row.profile.dataDir].filter { FileManager.default.fileExists(atPath: $0) }
  }

  var question: String {
    polish
      ? "Usunąć profil \(row.profile.title) aplikacji \(row.app.name)?"
      : "Delete the \(row.profile.title) profile of \(row.app.name)?"
  }

  /// What stops it from being deleted.
  var problem: String? {
    if let failure { return failure }
    guard running else { return nil }
    return polish
      ? "\(row.app.name) \(row.profile.title) jest uruchomiony. Najpierw go zakończ"
      : "\(row.app.name) \(row.profile.title) is running. Quit it first"
  }
}

/// The settings as the panel shows them.
struct PanelSettings {
  var conflict = false
  var logos = showLogos
  var login = SMAppService.mainApp.status == .enabled
  var shortcut = shortcutOn
  var askCodex = Twinkle.askCodex
  var menuBar = menuBarProfile
  var theme = PanelTheme.saved()
  var language = pickedLanguage  // nil follows the Mac
}

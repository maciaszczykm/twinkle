// Menu bar switcher for profiles of the Claude and Codex desktop apps: one account per profile.
// Clicking a profile brings its running instance to the front, or starts it. Profiles can be
// created and deleted from the menu, and `twinkle <profile> <command>` runs a command as one.
// A profile is nothing but folders, so the ones on disk are the list:
//   ~/.claude-<name>  ~/Library/Application Support/Claude-<Name>
//   ~/.codex-<name>   ~/Library/Application Support/Codex-<Name>
// Account details come from local files; live Codex limits are asked from the user's own Codex.

import AppKit
import ServiceManagement
import SwiftUI

// MARK: - Profiles

let home = FileManager.default.homeDirectoryForCurrentUser.path
// MARK: - Language

/// The language picked in the settings: "en", "pl", or nil to follow the Mac.
let languageKey = "Language"
var pickedLanguage: String? {
  let picked = UserDefaults.standard.string(forKey: languageKey)
  return ["en", "pl"].contains(picked ?? "") ? picked : nil
}

/// The interface's language: the one picked in the settings, else Polish where the Mac's
/// languages, or the language chosen for Twinkle in System Settings, put it before English.
/// `--lang pl|en` decides it for a snapshot.
func currentLanguage() -> String {
  if let flag = CommandLine.arguments.firstIndex(of: "--lang"), CommandLine.arguments.count > flag + 1 {
    return CommandLine.arguments[flag + 1] == "pl" ? "pl" : "en"
  }
  return pickedLanguage ?? Bundle.preferredLocalizations(from: ["en", "pl"]).first ?? "en"
}

/// Whether the interface is in Polish. Set again when the language is changed in the settings.
var polish = currentLanguage() == "pl"

/// The interface's text in Polish, by its English text. The command line stays in English.
let polishText: [String: String] = [
  "Default": "Domyślny",
  "Signed in": "Zalogowano",
  "Not signed in": "Nie zalogowano",
  "Sign in": "Zaloguj się",
  "Add to Favourites": "Dodaj do ulubionych",
  "Remove from Favourites": "Usuń z ulubionych",
  "Delete Profile…": "Usuń profil…",
  "New profile": "Nowy profil",
  "Name, such as client": "Nazwa, na przykład klient",
  "Create": "Utwórz",
  "Keeps its own sign-in and history. Sign in from a private browser window.":
    "Ma własne logowanie i historię. Zaloguj się w prywatnym oknie przeglądarki.",
  "Choose at least one app.": "Wybierz co najmniej jedną aplikację.",
  "Settings": "Ustawienia",
  "Language": "Język",
  "Auto": "Auto",
  "Show app logos": "Pokazuj logo aplikacji",
  "In this panel, in place of the apps' names": "W tym panelu, zamiast nazw aplikacji",
  "Open at login": "Otwieraj po zalogowaniu",
  "Claude and Codex are not installed.": "Claude i Codex nie są zainstalowane.",
  "create": "utwórz",
  "cancel": "anuluj",
  "move": "wybierz",
  "open": "otwórz",
  "close": "zamknij",
  "New Profile (⌘N)": "Nowy profil (⌘N)",
  "Cancel": "Anuluj",
  "Settings (⌘,)": "Ustawienia (⌘,)",
  "Close Settings": "Zamknij ustawienia",
  "Quit Twinkle": "Zakończ Twinkle",
  "Move to Trash": "Przenieś do Kosza",
  "Its sign-in, history and settings will be moved to the Trash.":
    "Jego logowanie, historia i ustawienia zostaną przeniesione do Kosza.",
  "Weekly": "Tydzień",
  "Reset": "Odnowiony",
  "running": "uruchomiony",
  "not running": "nieuruchomiony",
  "sign in to Claude Code with this profile to see its email and plan":
    "zaloguj się w Claude Code tym profilem, aby zobaczyć jego e-mail i plan",
]

/// `english` in the interface's language.
func tr(_ english: String) -> String { polish ? polishText[english] ?? english : english }

let defaultProfile = "default"  // the app as installed, with its usual folders; cannot be deleted

enum Kind { case claude, codex }

struct TargetApp {
  let name: String
  let kind: Kind
  let bundleID: String
  let configEnv: String  // points the app and its command line tool at a profile's config folder
  let dataEnv: String?  // Codex also wants its window data folder in the environment

  var configBase: String { "\(home)/.\(name.lowercased())" }
  var dataBase: String { "\(home)/Library/Application Support/\(name)" }
}

struct Profile {
  let name: String  // "default", or the lowercase suffix of the profile's folders
  let configDir: String
  let dataDir: String

  var isDefault: Bool { name == defaultProfile }
  var title: String { isDefault ? tr("Default") : name.capitalized }
}

let apps = [
  TargetApp(
    name: "Claude", kind: .claude, bundleID: "com.anthropic.claudefordesktop",
    configEnv: "CLAUDE_CONFIG_DIR", dataEnv: nil),
  TargetApp(
    name: "Codex", kind: .codex, bundleID: "com.openai.codex",
    configEnv: "CODEX_HOME", dataEnv: "CODEX_ELECTRON_USER_DATA_PATH"),
]

/// Where an app's command line tool is, if it is installed. A menu bar app does not get the
/// shell's PATH, so the usual install folders are checked as well.
func commandLineTool(of app: TargetApp) -> String? {
  let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
  let usual = ["/opt/homebrew/bin", "/usr/local/bin", "\(home)/.local/bin", "\(home)/.npm-global/bin", "\(home)/bin"]
  return (path + usual).map { "\($0)/\(app.name.lowercased())" }
    .first { FileManager.default.isExecutableFile(atPath: $0) }
}

func desktopApp(of app: TargetApp) -> URL? {
  NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID)
}

/// An app is offered when there is something to open: its desktop app or its command line tool.
/// Profile folders left behind by an app that is no longer installed do not count.
func isAvailable(_ app: TargetApp) -> Bool {
  desktopApp(of: app) != nil || commandLineTool(of: app) != nil
}

func isValidProfileName(_ name: String) -> Bool {
  // "profiles" and "shell-init" are commands of the command line tool, where a profile's name comes first.
  name != defaultProfile && !["profiles", "shell-init"].contains(name)
    && name.range(of: "^[a-z][a-z0-9-]{0,31}$", options: .regularExpression) != nil
}

/// The default profile, then every profile that has a folder on disk, by name.
func profiles(of app: TargetApp) -> [Profile] {
  var configDirs: [String: String] = [:]
  var dataDirs: [String: String] = [:]
  func scan(_ directory: String, prefix: String, into found: inout [String: String]) {
    for entry in (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? [] {
      let lowercased = entry.lowercased()
      guard lowercased.hasPrefix(prefix) else { continue }
      let name = String(lowercased.dropFirst(prefix.count))
      var isDirectory: ObjCBool = false
      let path = "\(directory)/\(entry)"
      guard isValidProfileName(name), FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
        isDirectory.boolValue
      else { continue }
      found[name] = path
    }
  }
  scan(home, prefix: ".\(app.name.lowercased())-", into: &configDirs)
  scan("\(home)/Library/Application Support", prefix: "\(app.name.lowercased())-", into: &dataDirs)

  let names = Set(configDirs.keys).union(dataDirs.keys).sorted()
  return [Profile(name: defaultProfile, configDir: app.configBase, dataDir: app.dataBase)]
    + names.map { profile(named: $0, of: app, configDir: configDirs[$0], dataDir: dataDirs[$0]) }
}

/// A profile's folders: the ones found on disk, or where new ones go.
func profile(named name: String, of app: TargetApp, configDir: String? = nil, dataDir: String? = nil) -> Profile {
  Profile(
    name: name, configDir: configDir ?? "\(app.configBase)-\(name)",
    dataDir: dataDir ?? "\(app.dataBase)-\(name.capitalized)")
}

/// What a command needs in its environment to use `profile`; nothing for the default.
func environment(for profile: Profile, of app: TargetApp) -> [String: String] {
  guard !profile.isDefault else { return [:] }
  var environment = [app.configEnv: profile.configDir]
  if let dataEnv = app.dataEnv { environment[dataEnv] = profile.dataDir }
  return environment
}

// MARK: - Running instances

let dataDirFlag = "--user-data-dir="

/// Command-line arguments of a process, read with sysctl (works for the user's own processes).
func arguments(of pid: pid_t) -> [String] {
  var mib = [CTL_KERN, KERN_PROCARGS2, pid]
  var size = 0
  guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else { return [] }
  var buffer = [UInt8](repeating: 0, count: size)
  guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return [] }

  // Layout: argc, executable path, NUL padding, then argc NUL-terminated arguments.
  let argc = buffer.withUnsafeBytes { Int($0.load(as: Int32.self)) }
  var index = MemoryLayout<Int32>.size
  while index < size, buffer[index] != 0 { index += 1 }
  while index < size, buffer[index] == 0 { index += 1 }

  var result: [String] = []
  while index < size, result.count < argc {
    let start = index
    while index < size, buffer[index] != 0 { index += 1 }
    result.append(String(decoding: buffer[start..<index], as: UTF8.self))
    index += 1
  }
  return result
}

/// The running instance of `app` that uses `profile`, if any.
func runningInstance(of app: TargetApp, profile: Profile) -> NSRunningApplication? {
  NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleID).first { instance in
    let dataDir = arguments(of: instance.processIdentifier)
      .first { $0.hasPrefix(dataDirFlag) }
      .map { String($0.dropFirst(dataDirFlag.count)) }
    return dataDir == (profile.isDefault ? nil : profile.dataDir)
  }
}

func launch(_ app: TargetApp, profile: Profile, completion: @escaping () -> Void = {}) {
  guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else { return completion() }
  let configuration = NSWorkspace.OpenConfiguration()
  configuration.createsNewApplicationInstance = true  // another profile may already be running
  configuration.environment = environment(for: profile, of: app)
  if !profile.isDefault { configuration.arguments = [dataDirFlag + profile.dataDir] }
  NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, _ in completion() }
}

/// Brings a profile's running instance to the front, or starts it.
func open(_ app: TargetApp, profile: Profile, completion: @escaping () -> Void = {}) {
  if let instance = runningInstance(of: app, profile: profile) {
    // Not activate(from:): that hands over this app's own place in front, and Twinkle is never
    // the front app, since its panel takes clicks without activating. macOS then ignores it.
    instance.activate(options: [.activateAllWindows])
    // An app whose window was closed stays running with nothing to show. Tell it what a click
    // on its Dock icon would: reopen. The event goes to this instance alone, by process.
    let reopen = NSAppleEventDescriptor(
      eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEReopenApplication),
      targetDescriptor: NSAppleEventDescriptor(processIdentifier: instance.processIdentifier),
      returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
    _ = try? reopen.sendEvent(options: [.noReply], timeout: 2)
    completion()
  } else {
    launch(app, profile: profile, completion: completion)
  }
}

// MARK: - Account details from local files

struct UsageWindow {
  let label: String
  let percent: Double
  let resetsAt: Date?  // nil when unknown
  private let hasReset: Bool

  /// For the tooltip: when the window resets, or that it has. Nil when unknown.
  var caption: String? {
    if let resetsAt { return (polish ? "Odnowienie: " : "Resets ") + dayAndTime.string(from: resetsAt) }
    return hasReset ? tr("Reset") : nil
  }

  /// A Codex rate limit window. One that has reset since it was read is empty again.
  init(minutes: Int, percent: Double, resetsAt: Date?) {
    label = minutes == 300 ? "5h" : minutes == 10080 ? "Week" : "\(minutes / 60)h"
    if let resetsAt, resetsAt > Date() {
      self.percent = percent
      self.resetsAt = resetsAt
      hasReset = false
    } else {
      self.percent = 0
      self.resetsAt = nil
      hasReset = true
    }
  }

  init(label: String, percent: Double) {
    self.label = label
    self.percent = percent
    resetsAt = nil
    hasReset = false
  }
}

struct Account {
  var email: String?
  var plan: String?
  var usage: [UsageWindow] = []
  var usageAsOf: Date?
  /// The desktop app is signed in, even if nothing says as whom. Its own files hold no readable
  /// email or plan; for Claude those come from Claude Code's sign-in.
  var desktopSignedIn = false

  var signedIn: Bool { email != nil || desktopSignedIn }
}

func readJSON(_ path: String) -> [String: Any]? {
  guard let data = FileManager.default.contents(atPath: path) else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func words(_ identifier: String) -> String {
  identifier.replacingOccurrences(of: "_", with: " ").capitalized
}

/// The last usage reading Claude Desktop saved for a profile. It has no reset times, so a
/// reading older than its window is dropped instead of shown as current.
func claudeUsage(dataDir: String) -> (windows: [UsageWindow], asOf: Date)? {
  guard let samples = readJSON("\(dataDir)/plan-usage-history.json")?["samples"] as? [[String: Any]],
    let sample = samples.last, let usage = sample["u"] as? [String: Any], let time = sample["t"] as? Double
  else { return nil }
  let asOf = Date(timeIntervalSince1970: time / 1000)
  let age = Date().timeIntervalSince(asOf)
  var windows: [UsageWindow] = []
  if let fiveHour = usage["fh"] as? Double, age < 5 * 3600 {
    windows.append(UsageWindow(label: "5h", percent: fiveHour))
  }
  if let week = usage["sd"] as? Double, age < 7 * 86400 {
    windows.append(UsageWindow(label: "Week", percent: week))
  }
  return windows.isEmpty ? nil : (windows, asOf)
}

func claudeAccount(configFile: String, dataDir: String) -> Account {
  var result = Account()
  if let (windows, asOf) = claudeUsage(dataDir: dataDir) {
    result.usage = windows
    result.usageAsOf = asOf
  }
  // Only whether the desktop app holds a sign-in is looked at, never the sign-in itself.
  result.desktopSignedIn = readJSON("\(dataDir)/config.json")?["oauth:tokenCacheV2"] != nil
  guard let account = readJSON(configFile)?["oauthAccount"] as? [String: Any] else { return result }
  var plan = (account["organizationType"] as? String).map { words($0.replacingOccurrences(of: "claude_", with: "")) }
  // The rate limit tier carries the Max multiplier, e.g. default_claude_max_5x.
  if let tier = account["organizationRateLimitTier"] as? String,
    let multiplier = tier.range(of: #"\d+x"#, options: .regularExpression)
  {
    plan = (plan ?? "") + " " + tier[multiplier]
  }
  // The record the desktop app writes, when Claude Code itself is not signed in, has no
  // organisation type. A team seat still names its plan: team_standard.
  if plan == nil, let seat = (account["seatTier"] as? String)?.split(separator: "_").first {
    plan = words(String(seat))
  }
  result.email = account["emailAddress"] as? String
  result.plan = plan
  return result
}

/// Claims of a JWT, decoded locally without verifying it.
func jwtClaims(_ token: String) -> [String: Any]? {
  let parts = token.split(separator: ".")
  guard parts.count >= 2 else { return nil }
  var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
  payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
  guard let data = Data(base64Encoded: payload) else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

/// The newest session logs under a year/month/day tree, newest first.
func newestFiles(in directory: String, depth: Int, limit: Int) -> [String] {
  let names = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []).sorted(by: >)
  if depth == 0 {
    return names.filter { $0.hasSuffix(".jsonl") }.prefix(limit).map { "\(directory)/\($0)" }
  }
  var result: [String] = []
  for name in names where result.count < limit {
    result += newestFiles(in: "\(directory)/\(name)", depth: depth - 1, limit: limit - result.count)
  }
  return result
}

func find(key: String, in value: Any) -> [String: Any]? {
  guard let dictionary = value as? [String: Any] else { return nil }
  if let match = dictionary[key] as? [String: Any] { return match }
  for child in dictionary.values {
    if let match = find(key: key, in: child) { return match }
  }
  return nil
}

/// The last rate limit snapshot Codex logged, with the time it was written.
func codexRateLimits(home: String) -> (limits: [String: Any], asOf: Date)? {
  for path in newestFiles(in: "\(home)/sessions", depth: 3, limit: 5) {
    guard let handle = FileHandle(forReadingAtPath: path) else { continue }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    try? handle.seek(toOffset: size > 512_000 ? size - 512_000 : 0)
    let tail = String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    for line in tail.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
      guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
        let limits = find(key: "rate_limits", in: event)
      else { continue }
      let attributes = try? FileManager.default.attributesOfItem(atPath: path)
      return (limits, attributes?[.modificationDate] as? Date ?? Date())
    }
  }
  return nil
}

// Live Codex limits, asked from the user's own Codex install. Codex checks with OpenAI using
// that profile's login; this app never touches the login itself.

var liveCodexUsage: [String: (windows: [UsageWindow], asOf: Date)] = [:]  // by CODEX_HOME, main thread only

let codexBinary = apps.first { $0.kind == .codex }.flatMap(commandLineTool(of:))

/// Starts `codex app-server` for one profile, asks for its rate limits and stops it again.
func fetchCodexUsage(home: String) -> [UsageWindow]? {
  guard let codexBinary, FileManager.default.fileExists(atPath: "\(home)/auth.json") else { return nil }
  let process = Process()
  process.executableURL = URL(fileURLWithPath: codexBinary)
  process.arguments = ["app-server"]
  process.environment = ProcessInfo.processInfo.environment.merging(["CODEX_HOME": home]) { $1 }
  let input = Pipe()
  let output = Pipe()
  process.standardInput = input
  process.standardOutput = output
  process.standardError = FileHandle.nullDevice
  guard (try? process.run()) != nil else { return nil }
  defer { if process.isRunning { process.terminate() } }
  DispatchQueue.global().asyncAfter(deadline: .now() + 15) { if process.isRunning { process.terminate() } }

  let requests = [
    #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"twinkle","title":"Twinkle","version":"1.0"}}}"#,
    #"{"method":"initialized"}"#,
    #"{"id":2,"method":"account/rateLimits/read"}"#,
  ]
  input.fileHandleForWriting.write(Data((requests.joined(separator: "\n") + "\n").utf8))

  // Replies are one JSON object per line; read until ours arrives or Codex exits.
  var buffer = Data()
  while true {
    let chunk = output.fileHandleForReading.availableData
    if chunk.isEmpty { return nil }
    buffer.append(chunk)
    while let newline = buffer.firstIndex(of: 0x0A) {
      let line = buffer[buffer.startIndex..<newline]
      buffer = buffer[buffer.index(after: newline)...]
      guard let reply = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
        reply["id"] as? Int == 2
      else { continue }
      guard let limits = (reply["result"] as? [String: Any])?["rateLimits"] as? [String: Any] else { return nil }
      return ["primary", "secondary"].compactMap { key in
        guard let window = limits[key] as? [String: Any], let percent = window["usedPercent"] as? Double else {
          return nil
        }
        return UsageWindow(
          minutes: window["windowDurationMins"] as? Int ?? 0, percent: percent,
          resetsAt: (window["resetsAt"] as? Double).map { Date(timeIntervalSince1970: $0) })
      }
    }
  }
}

var codexHomes: [String] {
  apps.filter { $0.kind == .codex }.flatMap(profiles(of:)).map(\.configDir)
}

func codexAccount(home: String) -> Account {
  var account = Account()
  if let tokens = readJSON("\(home)/auth.json")?["tokens"] as? [String: Any],
    let claims = (tokens["id_token"] as? String).flatMap(jwtClaims)
  {
    account.email = claims["email"] as? String
    let plan = (claims["https://api.openai.com/auth"] as? [String: Any])?["chatgpt_plan_type"] as? String
    account.plan = plan.map { $0.contains("business") ? "Business" : words($0) }
  }
  if let live = liveCodexUsage[home] {
    account.usage = live.windows
    account.usageAsOf = live.asOf
  } else if let (limits, asOf) = codexRateLimits(home: home) {
    for key in ["primary", "secondary"] {
      guard let window = limits[key] as? [String: Any], let percent = window["used_percent"] as? Double else { continue }
      account.usage.append(
        UsageWindow(
          minutes: window["window_minutes"] as? Int ?? 0, percent: percent,
          resetsAt: (window["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }))
    }
    account.usageAsOf = asOf
  }
  return account
}

// MARK: - Panel

/// Whether the panel shows Claude and Codex by their logos or by their names. Names are the
/// default: the logos are trademarks, shown only if the user asks. The menu bar always uses names.
let showLogosKey = "ShowAppLogos"
var showLogosOverride: Bool?  // set by the snapshot commands
var showLogos: Bool { showLogosOverride ?? UserDefaults.standard.bool(forKey: showLogosKey) }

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

func loadSections() -> [PanelSection] {
  apps.compactMap { app in
    let url = desktopApp(of: app)
    guard url != nil || commandLineTool(of: app) != nil else { return nil }
    return PanelSection(
      id: app.name, icon: url.flatMap { flatIcon(forFile: $0.path) },
      rows: profiles(of: app).map { profile in
        let account =
          switch app.kind {
          case .claude:
            // Claude Code keeps the default profile's account file next to ~/.claude, not inside it.
            claudeAccount(
              configFile: profile.isDefault ? "\(home)/.claude.json" : "\(profile.configDir)/.claude.json",
              dataDir: profile.dataDir)
          case .codex: codexAccount(home: profile.configDir)
          }
        return Row(
          id: "\(app.name) \(profile.name.capitalized)", app: app, profile: profile, account: account,
          running: runningInstance(of: app, profile: profile) != nil, hasDesktopApp: url != nil)
      })
  }
}

let dayAndTime: DateFormatter = {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: polish ? "pl_PL" : "en_GB")
  formatter.dateFormat = "EEE HH:mm"
  return formatter
}()

let timeOnly: DateFormatter = {
  let formatter = DateFormatter()
  formatter.dateFormat = "HH:mm"
  return formatter
}()

/// Favourite accounts are listed first and marked with a star. Kept by row id, such as "Claude Work".
let favouritesKey = "Favourites"
var favouritesOverride: [String]?  // set by the snapshot command
var favourites: [String] {
  favouritesOverride ?? UserDefaults.standard.stringArray(forKey: favouritesKey) ?? []
}

/// Every row in the order the panel lists them: favourites first, each group in its usual order.
func listed(_ sections: [PanelSection], starred: [String] = favourites) -> [(row: Row, icon: NSImage?)] {
  let all = sections.flatMap { section in section.rows.map { (row: $0, icon: section.icon) } }
  return all.filter { starred.contains($0.row.id) } + all.filter { !starred.contains($0.row.id) }
}

/// The panel's colours. It is always dark, whatever the system appearance.
func hex(_ value: UInt32) -> Color {
  Color(
    red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
}

enum Palette {
  static let panel = hex(0x15161A)
  static let border = hex(0x2E3038)
  static let text = hex(0xECECF0)
  static let muted = hex(0x7C7E8A)
  static let key = hex(0xC9CAD6)
  static let label = hex(0x8B8D9A)
  static let lit = hex(0x24262E)  // a row under the pointer or picked with the keyboard
  // A running row is tinted by its highest usage: green, then amber, then red. Each has a
  // brighter shade for the row under the pointer, and a grey leaning its way for secondary text.
  static let running = hex(0x1D3B29)
  static let runningLit = hex(0x254832)
  static let runningMuted = hex(0x8FA596)
  static let runningAmber = hex(0x3A3118)
  static let runningAmberLit = hex(0x483D1E)
  static let runningAmberMuted = hex(0xA89E85)
  static let runningRed = hex(0x3F2125)
  static let runningRedLit = hex(0x4D292D)
  static let runningRedMuted = hex(0xAA9092)

  /// The colour for a usage percentage: green, amber from half, red from four fifths.
  static func level(_ percent: Double) -> Int { percent < 50 ? 0 : percent < 80 ? 1 : 2 }
  static let rule = hex(0x2A2C33)
  static let green = hex(0x4ADE80)
  static let amber = hex(0xFBBF24)
  static let red = hex(0xF87171)
}

/// One usage limit as a line: the time left until it resets, a bar, and the percentage used.
/// Which limit it is, 5 hours or weekly, is in the tooltip.
struct BarView: View {
  let window: UsageWindow
  var labelColor = Palette.label
  static let width: CGFloat = 87
  private static let barWidth: CGFloat = 36

  private var color: Color { [Palette.green, Palette.amber, Palette.red][Palette.level(window.percent)] }
  private var percent: Int { Int(window.percent.rounded()) }

  /// The window's name, for the tooltip.
  private var name: String {
    if window.label == "Week" { return tr("Weekly") }
    return polish && window.label.hasSuffix("h") ? "\(window.label.dropLast()) godz." : window.label
  }

  /// Time until the window resets, in its largest whole unit. Its slot is kept when it is not
  /// known, so that bars and numbers line up on every row: Claude's saved reading has no reset times.
  private var timeLeft: String? {
    guard let resetsAt = window.resetsAt else { return nil }
    let minutes = max(Int(resetsAt.timeIntervalSinceNow / 60), 1)
    let hours = minutes / 60
    let days = hours / 24
    // One letter per unit; in Polish an hour is "g", for godzina.
    return minutes < 60 ? "\(minutes)m" : hours < 24 ? "\(hours)\(polish ? "g" : "h")" : "\(days)d"
  }

  var body: some View {
    HStack(spacing: 5) {
      Text(timeLeft ?? "").font(.system(size: 11)).monospacedDigit().foregroundStyle(labelColor)
        .lineLimit(1).minimumScaleFactor(0.8).frame(width: 23, alignment: .trailing)
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.12)).frame(width: Self.barWidth, height: 4)
        Capsule().fill(color).frame(width: Self.barWidth * min(max(window.percent, 0), 100) / 100, height: 4)
      }
      Text("\(percent)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Palette.text)
        .lineLimit(1).minimumScaleFactor(0.8).frame(width: 18, alignment: .trailing)
    }
    .help(["\(name) \(percent)%", window.caption].compactMap { $0 }.joined(separator: " · "))
  }
}

/// What the panel's controls do; the menu bar item supplies these.
/// A profile being created in the panel: the name typed so far and the apps it is for.
struct ProfileDraft {
  var name = ""
  var apps: [String] = Twinkle.apps.filter(isAvailable).map(\.name)  // by name
  var failure: String? = nil  // why creating it went wrong

  var title: String { name.capitalized }
  var chosen: [TargetApp] { Twinkle.apps.filter { isAvailable($0) && apps.contains($0.name) } }

  /// The apps among those chosen that do not have this profile yet.
  var missing: [TargetApp] { chosen.filter { app in !profiles(of: app).contains { $0.name == name } } }

  /// What stops the profile from being created, once something is typed.
  var problem: String? {
    if let failure { return failure }
    if name.isEmpty { return nil }
    if !isValidProfileName(name) { return polish ? "Nazwa \(title) jest zajęta. Wybierz inną." : "\(title) is taken. Pick another name." }
    if chosen.isEmpty { return tr("Choose at least one app.") }
    if missing.isEmpty { return polish ? "Profil \(title) już istnieje." : "\(title) already exists." }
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

struct PanelActions {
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
  var setLanguage: (String?) -> Void = { _ in }
  var confirmRemoval: () -> Void = {}
  var cancelRemoval: () -> Void = {}
  var quit: () -> Void = {}
}

/// A small symbol button that lights up under the pointer.
struct IconButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  // Declared without @State: its macro needs Xcode, and this builds with the command line tools alone.
  private let hovered = State(initialValue: false)

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 13)).foregroundStyle(hovered.wrappedValue ? Palette.text : Palette.muted)
        .frame(width: 20, height: 20).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered.wrappedValue = $0 }
    .help(help)
  }
}

/// One account: the app's icon with a green dot while it is running, the account and its plan,
/// and a bar per usage limit. A running row is tinted green.
/// The less common actions appear under the pointer.
struct RowView: View {
  let row: Row
  let icon: NSImage?
  let selected: Bool
  let actions: PanelActions
  private let hovered: State<Bool>  // see IconButton for why this is not @State

  // Settings are handed in, not read from here, so that a change to one redraws the row at once.
  let favourite: Bool
  let showLogos: Bool

  init(
    row: Row, icon: NSImage?, selected: Bool, favourite: Bool, showLogos: Bool, actions: PanelActions,
    hovered: Bool = false
  ) {
    self.favourite = favourite
    self.showLogos = showLogos
    self.row = row
    self.icon = icon
    self.selected = selected
    self.actions = actions
    self.hovered = State(initialValue: hovered)
  }

  private var background: Color {
    let lit = selected || hovered.wrappedValue
    if row.running {
      return [
        [Palette.running, Palette.runningLit], [Palette.runningAmber, Palette.runningAmberLit],
        [Palette.runningRed, Palette.runningRedLit],
      ][level][lit ? 1 : 0]
    }
    return lit ? Palette.lit : Palette.panel
  }

  /// How used up the account is, by its fullest limit.
  private var level: Int { Palette.level(row.account.usage.map(\.percent).max() ?? 0) }

  /// The running dot takes the colour of the row's tint.
  private var dotColor: Color { [Palette.green, Palette.amber, Palette.red][level] }

  /// Secondary text, leaning towards a running row's tint.
  private func secondary(_ plain: Color) -> Color {
    row.running ? [Palette.runningMuted, Palette.runningAmberMuted, Palette.runningRedMuted][level] : plain
  }

  private var subtitle: String {
    // Without its logo, the app is named here.
    [showLogos ? nil : row.app.name, row.profile.title, row.account.plan].compactMap { $0 }
      .joined(separator: " · ")
  }

  /// Tooltip: what does not fit in the row.
  private var details: String {
    var parts = [
      polish ? "\(row.app.name), profil \(row.profile.title)" : "\(row.app.name), \(row.profile.title) profile",
      tr(row.running ? "running" : "not running"),
    ]
    if let email = row.account.email { parts.insert(email, at: 0) }
    if row.account.email == nil, row.account.signedIn {
      parts.append(tr("sign in to Claude Code with this profile to see its email and plan"))
    }
    if let asOf = row.account.usageAsOf, Date().timeIntervalSince(asOf) > 15 * 60 {
      let formatter = Calendar.current.isDateInToday(asOf) ? timeOnly : dayAndTime
      parts.append((polish ? "użycie odczytane " : "usage updated ") + formatter.string(from: asOf))
    }
    return parts.joined(separator: ", ")
  }

  /// Stands in for the logo tile when logos are off: green while running, a hollow ring while not.
  private var status: some View {
    Group {
      if row.running {
        Circle().fill(dotColor).frame(width: 7, height: 7)
      } else {
        Circle().strokeBorder(Palette.muted.opacity(0.7), lineWidth: 1).frame(width: 7, height: 7)
      }
    }
    .frame(width: 12, height: 24)
  }

  private var tile: some View {
    ZStack(alignment: .bottomTrailing) {
      Group {
        if let icon { Image(nsImage: icon).resizable() }
      }
      .frame(width: 28, height: 28)
      if row.running {
        // The dot sits on the logo's corner, ringed in the row's colour to cut it out of the logo.
        ZStack {
          Circle().fill(background).frame(width: 10, height: 10)
          Circle().fill(dotColor).frame(width: 7, height: 7)
        }
        .offset(x: 0, y: 0)
      }
    }
  }

  var body: some View {
    Button(action: { actions.open(row) }) {
      HStack(spacing: 8) {
        if showLogos { tile } else { status }
        VStack(alignment: .leading, spacing: 1) {
          Text(row.account.email ?? tr(row.account.signedIn ? "Signed in" : "Not signed in"))
            .font(.system(size: 12)).foregroundStyle(Palette.text).lineLimit(1).truncationMode(.tail)
          HStack(spacing: 4) {
            Text(subtitle).font(.system(size: 11)).foregroundStyle(secondary(Palette.muted))
              .lineLimit(1)
            if favourite {
              Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Palette.amber)
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Group {
          if !row.account.signedIn {
            Text(tr("Sign in")).font(.system(size: 11)).foregroundStyle(Palette.key)
          } else {
            VStack(spacing: 3) {
              ForEach(row.account.usage, id: \.label) { BarView(window: $0, labelColor: secondary(Palette.label)) }
            }
          }
        }
        .frame(width: BarView.width, alignment: .trailing)
        .opacity(hovered.wrappedValue ? 0 : 1)  // the row's buttons take the usage's place
      }
      .padding(6)
      .background(background, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!row.hasDesktopApp)
    .help(details)
    // Beside the button, not inside it, so that their clicks are their own. They stand where
    // the usage is, which is hidden meanwhile.
    .overlay(alignment: .trailing) {
      if hovered.wrappedValue { rowActions.padding(.trailing, 6) }
    }
    .onHover { hovered.wrappedValue = $0 }
  }

  /// What can be done to the row besides opening it, shown under the pointer: make it a
  /// favourite, quit it while it is running, delete it while it is not. The default profile stays.
  private var rowActions: some View {
    HStack(spacing: 4) {
      RowAction(
        symbol: favourite ? "star.fill" : "star", tint: favourite ? Palette.amber : nil, lit: Palette.amber,
        help: tr(favourite ? "Remove from Favourites" : "Add to Favourites")
      ) { actions.toggleFavourite(row) }
      if row.running {
        RowAction(symbol: "xmark.circle", tint: nil, lit: Palette.text, help: (polish ? "Zakończ " : "Quit ") + row.app.name) {
          actions.quitInstance(row)
        }
      } else if !row.profile.isDefault {
        RowAction(symbol: "trash", tint: nil, lit: Palette.red, help: tr("Delete Profile…")) { actions.delete(row) }
      }
    }
  }
}

/// One of a row's actions: a small symbol that takes its colour under the pointer.
struct RowAction: View {
  let symbol: String
  let tint: Color?  // its colour at rest, when not the usual grey
  let lit: Color
  let help: String
  let action: () -> Void
  private let hovered = State(initialValue: false)

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 13))
        .foregroundStyle(hovered.wrappedValue ? lit : tint ?? Palette.key)
        .frame(width: 24, height: 24).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered.wrappedValue = $0 }
    .help(help)
  }
}

/// The form for a new profile, shown in the panel above its footer: a name, typed straight
/// into the panel, and the apps to create it for.
struct DraftView: View {
  let draft: ProfileDraft
  let actions: PanelActions

  private var note: String {
    if let problem = draft.problem { return problem }
    return tr("Keeps its own sign-in and history. Sign in from a private browser window.")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(tr("New profile")).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.label)

      HStack(spacing: 0) {
        if draft.name.isEmpty {
          caret
          Text(tr("Name, such as client")).foregroundStyle(Palette.muted).padding(.leading, 1)
        } else {
          Text(draft.name).foregroundStyle(Palette.text).lineLimit(1)
          caret
        }
        Spacer(minLength: 0)
      }
      .font(.system(size: 13))
      .padding(.horizontal, 8).frame(height: 28)
      .background(Palette.lit, in: RoundedRectangle(cornerRadius: 7))
      .overlay {
        RoundedRectangle(cornerRadius: 7)
          .strokeBorder(draft.problem == nil ? Palette.green.opacity(0.7) : Palette.red.opacity(0.8), lineWidth: 1)
      }

      HStack(spacing: 6) {
        let available = apps.filter(isAvailable)
        if available.count > 1 {
          ForEach(available, id: \.name) { app in
            chip(app.name, on: draft.apps.contains(app.name)) { actions.toggleDraftApp(app) }
          }
        }
        Spacer(minLength: 0)
        Button(action: actions.createProfile) {
          Text(tr("Create")).font(.system(size: 12, weight: .medium))
            .foregroundStyle(draft.ready ? Palette.panel : Palette.muted)
            .padding(.horizontal, 12).frame(height: 24)
            .background(draft.ready ? Palette.green : Palette.lit, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!draft.ready)
      }

      Text(note).font(.system(size: 11)).foregroundStyle(draft.problem == nil ? Palette.muted : Palette.red)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 4)
  }

  /// The insertion point, blinking.
  private var caret: some View {
    TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: 0.55)) { context in
      Rectangle().fill(Palette.green).frame(width: 1.5, height: 16)
        .opacity(Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0 ? 1 : 0)
    }
  }

  /// A toggle for one app: ticked and green while the profile will be created for it.
  private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: on ? "checkmark" : "plus").font(.system(size: 9, weight: .semibold))
        Text(title).font(.system(size: 12))
      }
      .foregroundStyle(on ? Palette.green : Palette.muted)
      .padding(.horizontal, 9).frame(height: 24)
      .background(on ? Palette.running : Color.clear, in: RoundedRectangle(cornerRadius: 7))
      .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(on ? Color.clear : Palette.border, lineWidth: 1) }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// A profile about to be deleted, while the panel asks whether to.
struct Removal {
  let row: Row
  var running = false  // it cannot be deleted while its app is open
  var folders: [String] = []  // what goes to the Trash
  var failure: String? = nil  // why moving them went wrong

  init(_ row: Row) {
    self.row = row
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
      ? "\(row.app.name) \(row.profile.title) jest uruchomiony. Najpierw go zakończ."
      : "\(row.app.name) \(row.profile.title) is running. Quit it first."
  }
}

/// Asks whether to delete a profile, in the panel above its footer.
struct RemovalView: View {
  let removal: Removal
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(removal.question).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.text)
        .fixedSize(horizontal: false, vertical: true)
      if let problem = removal.problem {
        Text(problem).font(.system(size: 11)).foregroundStyle(Palette.red).fixedSize(horizontal: false, vertical: true)
      } else {
        VStack(alignment: .leading, spacing: 3) {
          Text(tr("Its sign-in, history and settings will be moved to the Trash."))
            .font(.system(size: 11)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
          ForEach(removal.folders, id: \.self) { folder in
            Text(folder.replacingOccurrences(of: home, with: "~"))
              .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Palette.label)
              .lineLimit(1).truncationMode(.middle)
          }
        }
      }
      HStack(spacing: 6) {
        Spacer(minLength: 0)
        button(tr("Cancel"), text: Palette.key, fill: Palette.lit, action: actions.cancelRemoval)
        button(
          tr("Move to Trash"), text: removal.running ? Palette.muted : Palette.panel,
          fill: removal.running ? Palette.lit : Palette.red, action: actions.confirmRemoval
        )
        .disabled(removal.running)
      }
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 4)
  }

  private func button(_ title: String, text: Color, fill: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(text)
        .padding(.horizontal, 12).frame(height: 24)
        .background(fill, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// The settings as the panel shows them.
struct PanelSettings {
  var logos = showLogos
  var login = SMAppService.mainApp.status == .enabled
  var language = pickedLanguage  // nil follows the Mac
}

/// The settings, shown in the panel above its footer: one switch per setting.
struct SettingsView: View {
  let settings: PanelSettings
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Settings")).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.label)
        .padding(.bottom, 4)
      toggle(tr("Show app logos"), note: tr("In this panel, in place of the apps' names"), on: settings.logos, action: actions.toggleLogos)
      toggle(tr("Open at login"), note: nil, on: settings.login, action: actions.toggleLogin)
      HStack(spacing: 8) {
        Text(tr("Language")).font(.system(size: 13)).foregroundStyle(Palette.text)
        Spacer(minLength: 0)
        // The languages are named in themselves, so that either can be found from the other.
        HStack(spacing: 2) {
          choice(tr("Auto"), language: nil)
          choice("English", language: "en")
          choice("Polski", language: "pl")
        }
        .padding(2).background(Palette.lit, in: RoundedRectangle(cornerRadius: 8))
      }
      .padding(.vertical, 5)
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 2)
  }

  /// One language to pick from, lit while it is the one picked.
  private func choice(_ title: String, language: String?) -> some View {
    let on = settings.language == language
    return Button(action: { actions.setLanguage(language) }) {
      Text(title).font(.system(size: 12, weight: on ? .medium : .regular))
        .foregroundStyle(on ? Palette.panel : Palette.key)
        .padding(.horizontal, 8).frame(height: 20)
        .background(on ? Palette.green : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  /// A setting's name and a switch, green while it is on. The whole line is the button.
  private func toggle(_ title: String, note: String?, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 1) {
          Text(title).font(.system(size: 13)).foregroundStyle(Palette.text)
          if let note { Text(note).font(.system(size: 11)).foregroundStyle(Palette.muted) }
        }
        Spacer(minLength: 0)
        Capsule().fill(on ? Palette.green : Palette.border).frame(width: 30, height: 18)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(on ? Palette.panel : Palette.key).frame(width: 14, height: 14).padding(2)
          }
      }
      .padding(.vertical, 5).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// A key and what it does, for the footer.
struct KeyHint: View {
  let key: String
  let does: String

  var body: some View {
    HStack(spacing: 4) {
      Text(key).fontWeight(.medium).foregroundStyle(Palette.key)
      Text(does).foregroundStyle(Palette.muted)
    }
    .font(.system(size: 11)).lineLimit(1).fixedSize()
  }
}

struct PanelView: View {
  let sections: [PanelSection]
  let actions: PanelActions
  var selected: String? = nil  // the row picked with the keyboard
  var hoveredRow: String? = nil  // for snapshots
  var draft: ProfileDraft? = nil  // set while a new profile is being named
  var settings: PanelSettings? = nil  // set while the settings are shown
  var removal: Removal? = nil  // set while asking whether to delete a profile

  // The settings as they were when the panel was last drawn; see RowView.
  var starred: [String] = favourites
  var logos: Bool = showLogos

  private var rows: [(row: Row, icon: NSImage?)] { listed(sections, starred: starred) }

  private var summary: String {
    let count = rows.count
    let running = rows.filter(\.row.running).count
    if polish {
      // Polish has one form for 1, another for 2 to 4 (but not 12 to 14), and a third for the rest.
      func few(_ number: Int) -> Bool { (2...4).contains(number % 10) && !(12...14).contains(number % 100) }
      let accounts = count == 1 ? "konto" : few(count) ? "konta" : "kont"
      return "\(count) \(accounts) · \(running) \(few(running) ? "działają" : "działa")"
    }
    return "\(count) \(count == 1 ? "account" : "accounts") · \(running) running"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        HStack(alignment: .center, spacing: 5) {
          Image(nsImage: menuBarIcon()).renderingMode(.template).resizable().scaledToFit().frame(width: 15, height: 15)
          Text("Twinkle").font(.system(size: 15, weight: .medium))
        }
        .foregroundStyle(Palette.green)
        Spacer(minLength: 0)
        Text(summary).font(.system(size: 11)).foregroundStyle(Palette.muted)
      }
      .padding(.horizontal, 6).padding(.top, 4).padding(.bottom, 8)

      if rows.isEmpty {
        Text(tr("Claude and Codex are not installed."))
          .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(6)
      }
      VStack(spacing: 2) {
        ForEach(rows, id: \.row.id) { entry in
          RowView(
            row: entry.row, icon: entry.icon, selected: entry.row.id == selected,
            favourite: starred.contains(entry.row.id), showLogos: logos, actions: actions,
            hovered: entry.row.id == hoveredRow)
        }
      }

      Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      if let removal {
        RemovalView(removal: removal, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      } else if let draft {
        DraftView(draft: draft, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      } else if let settings {
        SettingsView(settings: settings, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      }
      HStack(spacing: 10) {
        if removal != nil {
          KeyHint(key: "esc", does: tr("cancel"))
        } else if draft != nil {
          KeyHint(key: "↩", does: tr("create"))
          KeyHint(key: "esc", does: tr("cancel"))
        } else {
          // With the settings shown there is room for one hint more, not three.
          if settings == nil { KeyHint(key: "↑↓", does: tr("move")) }
          KeyHint(key: "↩", does: tr("open"))
          if settings != nil { KeyHint(key: "esc", does: tr("close")) }
        }
        Spacer(minLength: 0)
        HStack(spacing: 2) {
          IconButton(
            symbol: draft == nil ? "plus" : "xmark", help: tr(draft == nil ? "New Profile (⌘N)" : "Cancel"),
            action: actions.newProfile)
          IconButton(
            symbol: settings == nil || draft != nil ? "gearshape" : "xmark",
            help: tr(settings == nil || draft != nil ? "Settings (⌘,)" : "Close Settings"), action: actions.showSettings)
          IconButton(symbol: "power", help: tr("Quit Twinkle"), action: actions.quit)
        }
      }
      .padding(.leading, 6).padding(.trailing, 2).padding(.top, 6)
    }
    .padding(8)
    .frame(width: 296)
    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.border, lineWidth: 0.5) }
    .environment(\.colorScheme, .dark)
  }
}

// MARK: - Menu bar item

/// A four-point sparkle: four tips joined by curves that pinch in towards the centre.
func sparkle(center: NSPoint, radius: CGFloat) -> NSBezierPath {
  let path = NSBezierPath()
  let tips = [(0.0, 1.0), (1.0, 0.0), (0.0, -1.0), (-1.0, 0.0)].map { NSPoint(x: $0.0, y: $0.1) }
  func point(_ unit: NSPoint, _ scale: CGFloat = 1) -> NSPoint {
    NSPoint(x: center.x + unit.x * radius * scale, y: center.y + unit.y * radius * scale)
  }
  path.move(to: point(tips[0]))
  for index in 0..<4 {
    let from = tips[index]
    let to = tips[(index + 1) % 4]
    // Each control point sits close to the centre, just off the axis of its tip.
    path.curve(
      to: point(to),
      controlPoint1: NSPoint(
        x: center.x + (from.x * 0.39 + to.x * 0.07) * radius, y: center.y + (from.y * 0.39 + to.y * 0.07) * radius),
      controlPoint2: NSPoint(
        x: center.x + (to.x * 0.39 + from.x * 0.07) * radius, y: center.y + (to.y * 0.39 + from.y * 0.07) * radius))
  }
  path.close()
  return path
}

/// Twinkle's menu bar icon while no profile is in front: a large sparkle and a small one.
func menuBarIcon() -> NSImage {
  menuBarFrame(app: nil, profile: nil, progress: 0)
}

/// Where `value` is between `start` and `end`, as 0 to 1.
func phase(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
  min(max((value - start) / (end - start), 0), 1)
}

/// The menu bar item, anywhere between idle and showing a profile. At `progress` 0 it is
/// Twinkle's sparkles alone; at 1 the app's name stands next to them, followed by the profile's
/// name in a badge. In between the name unfolds and the small sparkle twinkles: it shrinks and
/// comes back. One image, so that icon and text share a centre line, and a template, so macOS
/// colours it like the other menu bar items. The apps are named, never shown by their logos.
func menuBarFrame(app: TargetApp?, profile: Profile?, progress: CGFloat) -> NSImage {
  let font = NSFont.systemFont(ofSize: 13.5, weight: .medium)
  // The app's name, then the profile's in an outlined badge.
  let black: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.black]
  let name = NSAttributedString(
    string: app?.name ?? "", attributes: black.merging([.font: font]) { $1 })
  let badgeFont = NSFont.systemFont(ofSize: 12, weight: .medium)
  let badge = profile.map {
    NSAttributedString(string: $0.title, attributes: black.merging([.font: badgeFont]) { $1 })
  }

  let height: CGFloat = 20
  let side: CGFloat = 17  // the sparkles' slot
  let nameGap: CGFloat = 5
  let badgeGap: CGFloat = 5
  let badgePadding: CGFloat = 5
  let badgeHeight: CGFloat = 16
  let textWidth = name.size().width.rounded(.up)
  let badgeWidth = badge.map { $0.size().width.rounded(.up) + 2 * badgePadding } ?? 0
  let nameWidth = textWidth + (badge == nil ? 0 : badgeGap + badgeWidth + 0.5)

  let unfolded = 1 - pow(1 - phase(progress, from: 0.1, to: 1), 2)  // eases out
  let twinkle = 1 - 0.75 * sin(.pi * phase(progress, from: 0, to: 0.7))  // the small sparkle's size

  let width = side + ((nameGap + nameWidth) * unfolded).rounded(.up)
  let image = NSImage(size: NSSize(width: width, height: height), flipped: false) { _ in
    let slot = NSRect(x: 0, y: (height - side) / 2, width: side, height: side)
    // The sparkles are laid out on an 18 point grid.
    let grid = side / 18
    NSColor.black.setFill()
    sparkle(center: NSPoint(x: slot.minX + 7 * grid, y: slot.minY + 7 * grid), radius: 7 * grid).fill()
    sparkle(center: NSPoint(x: slot.minX + 14 * grid, y: slot.minY + 14 * grid), radius: 4 * grid * twinkle).fill()

    if unfolded > 0, let context = NSGraphicsContext.current?.cgContext {
      // Text is centred on its capital letters, which is how it looks centred next to icons.
      let baseline = ((height - font.capHeight) / 2).rounded()
      context.saveGState()
      context.clip(to: CGRect(x: slot.maxX, y: 0, width: width - slot.maxX, height: height))
      context.setAlpha(unfolded)
      name.draw(at: NSPoint(x: slot.maxX + nameGap, y: baseline + font.descender))
      if let badge {
        // The badge's text shares the name's baseline, and its outline is centred on that text.
        let frame = NSRect(
          x: slot.maxX + nameGap + textWidth + badgeGap,
          y: (baseline + badgeFont.capHeight / 2 - badgeHeight / 2).rounded(), width: badgeWidth, height: badgeHeight)
        NSColor.black.withAlphaComponent(0.8).setStroke()
        let outline = NSBezierPath(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), xRadius: 4.5, yRadius: 4.5)
        outline.lineWidth = 1
        outline.stroke()
        badge.draw(at: NSPoint(x: frame.minX + badgePadding, y: baseline + badgeFont.descender))
      }
      context.restoreGState()
    }
    return true
  }
  image.isTemplate = true
  image.accessibilityDescription = ["Twinkle", app?.name, profile?.title].compactMap { $0 }.joined(separator: " ")
  return image
}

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
      matching: [.keyDown], handler: { [weak self] event in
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
    if let index = draft.apps.firstIndex(of: app.name) { draft.apps.remove(at: index) } else { draft.apps.append(app.name) }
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

// MARK: - Command line
//   twinkle <profile> <command> [<argument>...]   run a command as a profile, such as: twinkle work claude
//   twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
//   twinkle profiles                              list the profiles
//   twinkle shell-init                            zsh completion, for eval "$(twinkle shell-init)" in zshrc

let appNames = apps.map { $0.name.lowercased() }

/// Every profile's name, the default one first.
var profileNames: [String] {
  var names: [String] = []
  for app in apps where isAvailable(app) {
    for profile in profiles(of: app) where !names.contains(profile.name) { names.append(profile.name) }
  }
  return names
}

/// Completion for zsh: profiles first, then `-a` with an app, or any command with its own completion.
let shellInit = """
  _twinkle() {
    if (( CURRENT == 2 )); then
      compadd ${(f)"$(command twinkle profiles)"}
    elif [[ $words[3] == -a ]]; then
      (( CURRENT == 4 )) && compadd \(appNames.joined(separator: " "))
    else
      (( CURRENT == 3 )) && compadd -- -a
      shift 2 words
      (( CURRENT -= 2 ))
      _normal
    fi
  }
  (( $+functions[compdef] )) && compdef _twinkle twinkle
  """

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--logos") { showLogosOverride = true }  // for the snapshot commands

if arguments.first == "shell-init" {
  print(shellInit)
  exit(0)
}

if arguments.first == "profiles" {
  print(profileNames.joined(separator: "\n"))
  exit(0)
}

// Anything else that is not an option names a profile.
if let name = arguments.first, !name.hasPrefix("-") {
  let usage = "Usage: twinkle <profile> <command> [<argument>...] | twinkle <profile> -a \(appNames.joined(separator: "|"))"
  guard profileNames.contains(name) else {
    fail("twinkle: no profile named \(name). Profiles: \(profileNames.joined(separator: ", "))\n\(usage)")
  }
  guard arguments.count > 1 else { fail(usage) }

  if arguments[1] == "-a" {
    guard arguments.count == 3, let app = apps.first(where: { $0.name.lowercased() == arguments[2].lowercased() }) else {
      fail(usage)
    }
    guard let profile = profiles(of: app).first(where: { $0.name == name }) else {
      fail("twinkle: \(app.name) has no \(name) profile.")
    }
    let done = DispatchSemaphore(value: 0)
    MainActor.assumeIsolated { open(app, profile: profile) { done.signal() } }
    _ = done.wait(timeout: .now() + 10)
    // Bringing an app forward is a request to the system; leaving at once can drop it. Wait
    // until the instance is in front, for a moment at most.
    let deadline = Date().addingTimeInterval(1.5)
    while Date() < deadline, runningInstance(of: app, profile: profile)?.isActive != true {
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    exit(0)
  }

  // Point each app's command line tool at the profile, then become the command. The default
  // profile is the tools' own default, so there the variables are cleared instead.
  for app in apps {
    if let profile = profiles(of: app).first(where: { $0.name == name }), !profile.isDefault {
      setenv(app.configEnv, profile.configDir, 1)
    } else {
      unsetenv(app.configEnv)
    }
  }
  let command = Array(arguments.dropFirst())
  var argv = command.map { strdup($0) } + [nil]
  execvp(command[0], &argv)
  fail("twinkle: \(command[0]): \(String(cString: strerror(errno)))")
}

// MARK: - Entry point

// `--list` prints what the panel would show (without email addresses), for checking from a terminal.
if CommandLine.arguments.contains("--list") || CommandLine.arguments.contains("--snapshot") {
  for home in codexHomes {
    if let windows = fetchCodexUsage(home: home) { liveCodexUsage[home] = (windows, Date()) }
  }
}

if CommandLine.arguments.contains("--list") {
  for row in loadSections().flatMap(\.rows) {
    let usage = row.account.usage.map { "\($0.label) \(Int($0.percent))%" }.joined(separator: ", ")
    print(
      "\(row.id): \(row.running ? "running" : "not running")",
      "email \(row.account.email == nil ? "missing" : "found")",
      "plan \(row.account.plan ?? "-")",
      "usage \(usage.isEmpty ? "-" : usage)", separator: " | ")
  }
  exit(0)
}

// `--snapshot <file.png> [--dark] [--demo] [--sample] [--draft [name]] [--settings] [--delete] [--hover <n>]` renders the panel to an image, for checking its look without opening the menu.
if let flag = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > flag + 1 {
  MainActor.assumeIsolated {
    let dark = CommandLine.arguments.contains("--dark")
    // --demo fakes a nearly used up account and a hovered row, to check states that are rare in real data.
    let demo = CommandLine.arguments.contains("--demo")
    var sections = loadSections()
    if demo { favouritesOverride = sections.last?.rows.last.map { [$0.id] } }
    if demo, let first = sections.first?.rows.first {
      var account = first.account
      account.usage = [
        UsageWindow(minutes: 300, percent: 88, resetsAt: Date().addingTimeInterval(18 * 60 + 30)),
        UsageWindow(minutes: 10080, percent: 63, resetsAt: Date().addingTimeInterval(3 * 86400)),
      ]
      let row = Row(
        id: first.id, app: first.app, profile: first.profile, account: account, running: first.running,
        hasDesktopApp: first.hasDesktopApp)
      sections[0] = PanelSection(id: sections[0].id, icon: sections[0].icon, rows: [row] + sections[0].rows.dropFirst())
    }
    // --delete asks whether to delete the last profile that is not the default one.
    var snapshotRemoval: Removal?
    // --draft [name] shows the new profile form, with that name typed.
    var snapshotDraft: ProfileDraft?
    if let at = CommandLine.arguments.firstIndex(of: "--draft") {
      snapshotDraft = ProfileDraft()
      if CommandLine.arguments.count > at + 1, !CommandLine.arguments[at + 1].hasPrefix("--") {
        snapshotDraft?.type(CommandLine.arguments[at + 1])
      }
    }
    // --sample swaps in made-up accounts and a profile called Work, for a picture that can be published.
    let sample = CommandLine.arguments.contains("--sample")
    if sample {
      let hour: TimeInterval = 3600
      sections = sections.map { section in
        PanelSection(
          id: section.id, icon: section.icon,
          rows: section.rows.map { row in
            let personal = row.profile.isDefault
            var account = Account(email: personal ? "alex@example.com" : "alex@work.example.com")
            switch row.app.kind {
            case .claude:
              account.plan = personal ? "Pro" : "Team"
              account.usage = [
                UsageWindow(label: "5h", percent: personal ? 42 : 8),
                UsageWindow(label: "Week", percent: personal ? 27 : 23),
              ]
            case .codex:
              account.plan = personal ? "Plus" : "Business"
              account.usage = [
                UsageWindow(minutes: 300, percent: personal ? 18 : 92, resetsAt: Date().addingTimeInterval(3.5 * hour)),
                UsageWindow(
                  minutes: 10080, percent: personal ? 61 : 12, resetsAt: Date().addingTimeInterval(4.5 * 24 * hour)),
              ]
            }
            let profile =
              personal
              ? row.profile : Profile(name: "work", configDir: row.profile.configDir, dataDir: row.profile.dataDir)
            return Row(
              id: row.id, app: row.app, profile: profile, account: account,
              running: personal, hasDesktopApp: row.hasDesktopApp)
          })
      }
    }
    if CommandLine.arguments.contains("--delete") {
      snapshotRemoval = listed(sections).map(\.row).last { !$0.profile.isDefault }.map(Removal.init)
      // The made-up profile has no folders; show the ones it would have, not the real profile's.
      if sample, let row = snapshotRemoval?.row {
        let made = profile(named: row.profile.name, of: row.app)
        snapshotRemoval?.folders = [made.configDir, made.dataDir]
      }
    }
    // --hover <n> puts the pointer on the nth row, counted from 1, which shows its actions.
    var snapshotHover: String?
    if let at = CommandLine.arguments.firstIndex(of: "--hover"), CommandLine.arguments.count > at + 1,
      let number = Int(CommandLine.arguments[at + 1])
    {
      let rows = listed(sections).map(\.row)
      if rows.indices.contains(number - 1) { snapshotHover = rows[number - 1].id }
    }
    let renderer = ImageRenderer(
      content: PanelView(
        sections: sections, actions: PanelActions(), selected: snapshotRemoval?.row.id ?? (demo ? sections[0].rows.dropFirst().first?.id : nil),
        hoveredRow: snapshotHover ?? (demo ? sections.last?.rows.first?.id : nil), draft: snapshotDraft,
        settings: CommandLine.arguments.contains("--settings") ? PanelSettings() : nil,
        removal: snapshotRemoval
      )
      .padding(16).background(sample ? Color.clear : Color(white: dark ? 0.08 : 0.55)))
    renderer.scale = 2
    guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
      let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    else { exit(1) }
    try? png.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
  }
  exit(0)
}

// `--snapshot-label <file.png>` renders the menu bar item for every profile and its animation, to check them.
if let flag = CommandLine.arguments.firstIndex(of: "--snapshot-label"), CommandLine.arguments.count > flag + 1 {
  // Every profile as shown, then the animation's frames for the last one.
  let shown = apps.filter { desktopApp(of: $0) != nil }.flatMap { app in profiles(of: app).map { (app, $0) } }
  var items = shown.map { menuBarFrame(app: $0.0, profile: $0.1, progress: 1) }
  if let last = shown.last {
    items += stride(from: 0.0, through: 1.0, by: 0.125).map { menuBarFrame(app: last.0, profile: last.1, progress: $0) }
  }
  let rowHeight: CGFloat = 24
  let size = NSSize(width: 140, height: CGFloat(items.count) * rowHeight)
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 4, pixelsHigh: Int(size.height) * 4, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  NSColor(white: 0.9, alpha: 1).setFill()
  NSRect(origin: .zero, size: size).fill()
  for (index, item) in items.enumerated() {
    let y = CGFloat(items.count - 1 - index) * rowHeight + (rowHeight - item.size.height) / 2
    item.draw(in: NSRect(origin: NSPoint(x: 10, y: y), size: item.size))
  }
  NSGraphicsContext.restoreGraphicsState()
  try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
  exit(0)
}

let delegate = Switcher()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()

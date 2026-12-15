// The apps, their profiles on disk, and their running instances.

import AppKit

let home = FileManager.default.homeDirectoryForCurrentUser.path

let defaultProfile = "default"  // the app as installed, with its usual folders; cannot be deleted

enum Kind { case claude, codex, gemini }

struct TargetApp {
  let name: String
  let kind: Kind
  let bundleID: String
  let configEnv: String?  // points the app and its command line tool at a profile's config folder
  let dataEnv: String?  // Codex also wants its window data folder in the environment

  var configBase: String { configBase(in: home) }
  var dataBase: String { dataBase(in: home) }

  func configBase(in home: String) -> String { "\(home)/.\(name.lowercased())" }
  func dataBase(in home: String) -> String { "\(home)/Library/Application Support/\(name)" }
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
  TargetApp(name: "Gemini", kind: .gemini, bundleID: "com.google.GeminiMacOS", configEnv: nil, dataEnv: nil),
]

let profileApps = apps.filter { $0.configEnv != nil }

/// Where an app's command line tool is, if it is installed. A menu bar app does not get the
/// shell's PATH, so the usual install folders are checked as well.
func commandLineTool(of app: TargetApp) -> String? {
  guard app.configEnv != nil else { return nil }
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

/// Names that cannot be profiles: the default one has no suffix, and "profiles" and "shell-init"
/// are commands of the command line tool, where a profile's name comes first.
func isReservedProfileName(_ name: String) -> Bool {
  [defaultProfile, "profiles", "shell-init"].contains(name)
}

/// A name ends in a letter or a digit: a trailing hyphen would leave a folder such as ".claude-work-".
func isValidProfileName(_ name: String) -> Bool {
  !isReservedProfileName(name)
    && name.range(of: "^[a-z]([a-z0-9-]{0,30}[a-z0-9])?$", options: .regularExpression) != nil
}

/// The default profile, then every profile that has a folder on disk, by name.
func profiles(of app: TargetApp) -> [Profile] { profiles(of: app, in: home) }

/// The same, read from another home folder; the tests use it.
func profiles(of app: TargetApp, in home: String) -> [Profile] {
  // Gemini manages its own sign-in. Never scan its folders or treat CLI data as desktop profiles.
  guard app.kind != .gemini else { return [Profile(name: defaultProfile, configDir: "", dataDir: "")] }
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
  return [Profile(name: defaultProfile, configDir: app.configBase(in: home), dataDir: app.dataBase(in: home))]
    + names.map { profile(named: $0, of: app, in: home, configDir: configDirs[$0], dataDir: dataDirs[$0]) }
}

/// A profile's folders: the ones found on disk, or where new ones go.
func profile(
  named name: String, of app: TargetApp, in home: String = home, configDir: String? = nil, dataDir: String? = nil
) -> Profile {
  Profile(
    name: name, configDir: configDir ?? "\(app.configBase(in: home))-\(name)",
    dataDir: dataDir ?? "\(app.dataBase(in: home))-\(name.capitalized)")
}

/// Makes a new profile's folders, for their owner alone: they will hold a sign-in and history, and
/// other users of the Mac can look into the home folder. One that is already there is left as it is.
func createFolders(of profile: Profile) throws {
  for directory in [profile.configDir, profile.dataDir] {
    try FileManager.default.createDirectory(
      atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
  }
}

/// What a command needs in its environment to use `profile`; nothing for the default.
func environment(for profile: Profile, of app: TargetApp) -> [String: String] {
  guard !profile.isDefault, let configEnv = app.configEnv else { return [:] }
  var environment = [configEnv: profile.configDir]
  if let dataEnv = app.dataEnv { environment[dataEnv] = profile.dataDir }
  return environment
}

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
    if app.kind == .gemini { return profile.isDefault }
    let dataDir = arguments(of: instance.processIdentifier)
      .first { $0.hasPrefix(dataDirFlag) }
      .map { String($0.dropFirst(dataDirFlag.count)) }
    return dataDir == (profile.isDefault ? nil : profile.dataDir)
  }
}

/// Called when macOS could not open an app. The command line prints it; the panel offers another try.
/// It may run on any thread.
var reportLaunchFailure: (TargetApp, Profile, Error) -> Void = { app, profile, error in
  FileHandle.standardError.write(
    Data("twinkle: could not open \(app.name) \(profile.name): \(error.localizedDescription)\n".utf8))
}

func launch(_ app: TargetApp, profile: Profile, completion: @escaping () -> Void = {}) {
  guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) else {
    reportLaunchFailure(app, profile, CocoaError(.fileNoSuchFile))
    return completion()
  }
  let configuration = NSWorkspace.OpenConfiguration()
  if app.kind != .gemini {
    configuration.createsNewApplicationInstance = true  // another profile may already be running
    configuration.environment = environment(for: profile, of: app)
    if !profile.isDefault { configuration.arguments = [dataDirFlag + profile.dataDir] }
  }
  NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
    if let error { reportLaunchFailure(app, profile, error) }
    completion()
  }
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

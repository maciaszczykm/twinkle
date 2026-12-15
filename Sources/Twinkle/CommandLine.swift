// The `twinkle` command:
//   twinkle <profile> <command> [<argument>...]   run a command as a profile, such as: twinkle work claude
//   twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
//   twinkle default -a gemini                     open or focus Gemini for Mac
//   twinkle profiles                              list the profiles
//   twinkle shell-init                            zsh completion, for eval "$(twinkle shell-init)" in zshrc
//   twinkle --help | -h | --version               the usage, or the version
// Typed with no arguments in a terminal, it prints the usage too, instead of starting a second menu bar app.

import AppKit

let appNames = profileApps.map { $0.name.lowercased() }

/// Completion for zsh: profiles first, then `-a` with an app, or any command with its own completion.
let shellInit = """
  _twinkle() {
    if (( CURRENT == 2 )); then
      compadd ${(f)"$(command twinkle profiles)"}
    elif [[ $words[3] == -a ]]; then
      if (( CURRENT == 4 )); then
        compadd \(appNames.joined(separator: " "))
        if [[ $words[2] == default ]]; then compadd gemini; fi
      fi
    else
      (( CURRENT == 3 )) && compadd -- -a
      shift 2 words
      (( CURRENT -= 2 ))
      _normal
    fi
  }
  (( $+functions[compdef] )) && compdef _twinkle twinkle
  """

/// What the arguments ask for. Working it out is `parseCommandLine`; doing it is `runCommandLine`.
enum CommandLineAction: Equatable {
  case notCommandLine  // not for the command line: go on as the menu bar app
  case help
  case version
  case shellInit
  case listProfiles([String])
  case open(app: String, profile: String)  // the app's name and the profile's, as in `profiles(of:)`
  case run(command: [String], set: [String: String], unset: [String])
  case fail(String)
}

/// What the command line needs to know about one app: its profiles, and whether it is offered at all.
struct AppProfiles {
  let app: TargetApp
  let profiles: [Profile]
  let isAvailable: Bool
}

/// The apps and their profiles as they are on this Mac.
func currentAppProfiles() -> [AppProfiles] {
  apps.map { AppProfiles(app: $0, profiles: profiles(of: $0), isAvailable: isAvailable($0)) }
}

let usageText = """
  Usage:
    twinkle <profile> <command> [<argument>...]   run a command as a profile, such as: twinkle work claude
    twinkle <profile> -a \(appNames.joined(separator: "|"))             bring the profile's desktop app to the front, or start it
    twinkle default -a gemini                     open or focus Gemini for Mac
    twinkle profiles                              list the profiles
    twinkle shell-init                            zsh completion, for eval "$(twinkle shell-init)" in zshrc
    twinkle --help | -h | --version               this text, or the version
  """

let shortUsage =
  "Usage: twinkle <profile> <command> [<argument>...] | twinkle <profile> -a \(appNames.joined(separator: "|")) | twinkle default -a gemini"

/// Works out what `arguments` (without the program's name) ask for, touching nothing: the world
/// comes in as `world`, so tests need no profile folders.
func parseCommandLine(_ arguments: [String], world: [AppProfiles]) -> CommandLineAction {
  // Only the first argument counts, so the options of the debug commands pass untouched.
  switch arguments.first {
  case "--help", "-h": return .help
  case "--version": return .version
  case "shell-init": return .shellInit
  default: break
  }

  // Every profile's name, the default one first.
  var names: [String] = []
  for entry in world where entry.isAvailable {
    for profile in entry.profiles where !names.contains(profile.name) { names.append(profile.name) }
  }
  if arguments.first == "profiles" { return .listProfiles(names) }

  // Anything else that is not an option names a profile.
  guard let name = arguments.first, !name.hasPrefix("-") else { return .notCommandLine }
  guard names.contains(name) else {
    return .fail("twinkle: no profile named \(name). Profiles: \(names.joined(separator: ", "))\n\(shortUsage)")
  }
  guard arguments.count > 1 else { return .fail(shortUsage) }

  if arguments[1] == "-a" {
    guard arguments.count == 3,
      let entry = world.first(where: { $0.app.name.lowercased() == arguments[2].lowercased() })
    else {
      return .fail(shortUsage)
    }
    if entry.app.kind == .gemini && !entry.isAvailable { return .fail("twinkle: Gemini is not installed.") }
    guard entry.profiles.contains(where: { $0.name == name }) else {
      return .fail("twinkle: \(entry.app.name) has no \(name) profile.")
    }
    return .open(app: entry.app.name, profile: name)
  }

  let command = Array(arguments.dropFirst())

  // Running an app's own tool as a profile it does not have would quietly run the default
  // account, which is never what was meant. Other commands may use only some of the apps.
  let tool = (command[0] as NSString).lastPathComponent.lowercased()
  if name != defaultProfile, let entry = world.first(where: { $0.app.name.lowercased() == tool }),
    !entry.profiles.contains(where: { $0.name == name })
  {
    return .fail("twinkle: \(entry.app.name) has no \(name) profile.")
  }

  // Point each app's command line tool at the profile. The default profile is the tools' own
  // default, so there the variables are cleared instead.
  var set: [String: String] = [:]
  var unset: [String] = []
  for entry in world {
    guard let configEnv = entry.app.configEnv else { continue }
    if let profile = entry.profiles.first(where: { $0.name == name }), !profile.isDefault {
      set[configEnv] = profile.configDir
    } else {
      unset.append(configEnv)
    }
  }
  return .run(command: command, set: set, unset: unset)
}

/// The version of the app this binary belongs to. Run through the Homebrew link, the binary has
/// no bundle of its own, so the Info.plist is looked for next to `Contents/MacOS` as well.
func appVersion() -> String? {
  func version(_ info: [String: Any]?) -> String? { info?["CFBundleShortVersionString"] as? String }
  if let found = version(Bundle.main.infoDictionary) { return found }
  guard let executable = Bundle.main.executablePath ?? CommandLine.arguments.first else { return nil }
  let real = URL(fileURLWithPath: executable).resolvingSymlinksInPath()
  let plist = real.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
  return version(NSDictionary(contentsOf: plist) as? [String: Any])
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write(Data((message + "\n").utf8))
  exit(1)
}

/// Runs the command line, if the arguments are one: a profile's command, `profiles`, `shell-init`
/// or the help. Returns when they are not, to go on as the menu bar app.
func runCommandLine() {
  let arguments = Array(CommandLine.arguments.dropFirst())
  if arguments.contains("--logos") { showLogosOverride = true }  // for the snapshot commands

  // The command run through its link has no bundle identifier, while the app started by the
  // system or by `open` has one; so a bare `twinkle` with none was typed in a terminal.
  if arguments.isEmpty, Bundle.main.bundleIdentifier == nil {
    print(usageText)
    exit(0)
  }

  if arguments.first == "--snapshot" || arguments.first == "--snapshot-label" { return }
  switch parseCommandLine(arguments, world: currentAppProfiles()) {
  case .notCommandLine:
    return
  case .help:
    print(usageText)
    exit(0)
  case .version:
    print(appVersion().map { "twinkle \($0)" } ?? "twinkle (unknown version)")
    exit(0)
  case .shellInit:
    print(shellInit)
    exit(0)
  case .listProfiles(let names):
    print(names.joined(separator: "\n"))
    exit(0)
  case .fail(let message):
    fail(message)
  case .open(let appName, let name):
    guard let app = apps.first(where: { $0.name == appName }),
      let profile = profiles(of: app).first(where: { $0.name == name })
    else { fail(shortUsage) }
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
  case .run(let command, let set, let unset):
    for (variable, value) in set { setenv(variable, value, 1) }
    for variable in unset { unsetenv(variable) }
    var argv = command.map { strdup($0) } + [nil]
    execvp(command[0], &argv)
    fail("twinkle: \(command[0]): \(String(cString: strerror(errno)))")
  }
}

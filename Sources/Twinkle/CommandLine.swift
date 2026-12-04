// The `twinkle` command:
//   twinkle <profile> <command> [<argument>...]   run a command as a profile, such as: twinkle work claude
//   twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
//   twinkle profiles                              list the profiles
//   twinkle shell-init                            zsh completion, for eval "$(twinkle shell-init)" in zshrc

import AppKit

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

/// Runs the command line, if the arguments are one: a profile's command, `profiles` or
/// `shell-init`. Returns when they are not, to go on as the menu bar app.
func runCommandLine() {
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
    let usage =
      "Usage: twinkle <profile> <command> [<argument>...] | twinkle <profile> -a \(appNames.joined(separator: "|"))"
    guard profileNames.contains(name) else {
      fail("twinkle: no profile named \(name). Profiles: \(profileNames.joined(separator: ", "))\n\(usage)")
    }
    guard arguments.count > 1 else { fail(usage) }

    if arguments[1] == "-a" {
      guard arguments.count == 3, let app = apps.first(where: { $0.name.lowercased() == arguments[2].lowercased() })
      else {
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
}

import Testing

@testable import Twinkle

@Suite struct CommandLineTests {
  private let claude = apps.first { $0.kind == .claude }!
  private let codex = apps.first { $0.kind == .codex }!

  private func profile(_ name: String, _ app: TargetApp) -> Profile {
    name == defaultProfile
      ? Profile(name: name, configDir: "/p/.\(app.name.lowercased())", dataDir: "/p/data")
      : Profile(name: name, configDir: "/p/.\(app.name.lowercased())-\(name)", dataDir: "/p/data-\(name)")
  }

  /// Profile names per app; the Codex app is offered unless said otherwise.
  private func world(claude names: [String], codex other: [String], codexAvailable: Bool = true) -> [AppProfiles] {
    [
      AppProfiles(app: claude, profiles: names.map { profile($0, claude) }, isAvailable: true),
      AppProfiles(app: codex, profiles: other.map { profile($0, codex) }, isAvailable: codexAvailable),
    ]
  }

  /// "work" is in both apps, "solo" only in Claude.
  private func parse(_ arguments: [String]) -> CommandLineAction {
    parseCommandLine(arguments, world: world(claude: ["default", "work", "solo"], codex: ["default", "work"]))
  }

  @Test(arguments: [["--help"], ["-h"], ["--help", "extra"]])
  func helpFlags(_ arguments: [String]) {
    #expect(parse(arguments) == .help)
  }

  @Test func geminiOpensOnlyTheInstalledDesktopDefault() throws {
    let app = try #require(apps.first { $0.kind == .gemini })
    let base = world(claude: ["default", "work"], codex: ["default"])
    func action(_ args: [String], installed: Bool = true) -> CommandLineAction {
      let entry = AppProfiles(app: app, profiles: profiles(of: app, in: "/test"), isAvailable: installed)
      return parseCommandLine(args, world: base + [entry])
    }
    #expect(action(["default", "-a", "gemini"]) == .open(app: "Gemini", profile: "default"))
    #expect(action(["default", "-a", "gemini"], installed: false) == .fail("twinkle: Gemini is not installed."))
    #expect(action(["work", "-a", "gemini"]) == .fail("twinkle: Gemini has no work profile."))
    #expect(action(["work", "/bin/gemini"]) == .fail("twinkle: Gemini has no work profile."))
    #expect(action(["work", "env"]) == parseCommandLine(["work", "env"], world: base))
  }

  @Test func versionFlag() {
    #expect(parse(["--version"]) == .version)
  }

  @Test func helpAfterTheFirstArgumentIsLeftToTheCommand() {
    guard case .run(let command, _, _) = parse(["work", "--help"]) else {
      Issue.record("expected a run")
      return
    }
    #expect(command == ["--help"])
  }

  @Test(arguments: [
    [], ["--list"], ["--snapshot", "x.png"], ["--snapshot-label", "x.png"], ["--logos"], ["--lang", "pl"],
    ["--sample"], ["--demo"], ["--draft"], ["--settings"], ["--delete"], ["--hover", "1"], ["--dark"],
    ["-psn_0_12345"],
  ])
  func debugFlagsAndNothingGoOnAsTheApp(_ arguments: [String]) {
    #expect(parse(arguments) == .notCommandLine)
  }

  @Test func listsProfilesDefaultFirst() {
    #expect(parse(["profiles"]) == .listProfiles(["default", "work", "solo"]))
  }

  @Test func leavesOutProfilesOfAppsThatAreNotAvailable() {
    let only = world(claude: ["default"], codex: ["default", "ghost"], codexAvailable: false)
    #expect(parseCommandLine(["profiles"], world: only) == .listProfiles(["default"]))
  }

  @Test func shellInit() {
    #expect(parse(["shell-init"]) == .shellInit)
  }

  @Test func unknownProfileFailsAndListsTheProfiles() {
    guard case .fail(let message) = parse(["nope", "zsh"]) else {
      Issue.record("expected a failure")
      return
    }
    #expect(message.hasPrefix("twinkle: no profile named nope. Profiles: default, work, solo\n"))
  }

  @Test func profileWithoutCommandFailsWithUsage() {
    #expect(parse(["work"]) == .fail(shortUsage))
  }

  @Test func opensAnAppsProfile() {
    #expect(parse(["work", "-a", "claude"]) == .open(app: "Claude", profile: "work"))
    #expect(parse(["work", "-a", "CODEX"]) == .open(app: "Codex", profile: "work"))
  }

  @Test func unknownAppForDashAFailsWithUsage() {
    #expect(parse(["work", "-a", "vim"]) == .fail(shortUsage))
    #expect(parse(["work", "-a"]) == .fail(shortUsage))
  }

  @Test func appWithoutTheProfileCannotBeOpened() {
    #expect(parse(["solo", "-a", "codex"]) == .fail("twinkle: Codex has no solo profile."))
  }

  @Test func commandForAProfileEveryAppHasSetsBothVariables() {
    #expect(
      parse(["work", "zsh", "-l"])
        == .run(
          command: ["zsh", "-l"],
          set: ["CLAUDE_CONFIG_DIR": "/p/.claude-work", "CODEX_HOME": "/p/.codex-work"], unset: []))
  }

  @Test func defaultProfileClearsTheVariables() {
    #expect(
      parse(["default", "claude"])
        == .run(command: ["claude"], set: [:], unset: ["CLAUDE_CONFIG_DIR", "CODEX_HOME"]))
  }

  @Test func profileOfOneAppSetsItsVariableAndClearsTheOther() {
    #expect(
      parse(["solo", "zsh"])
        == .run(command: ["zsh"], set: ["CLAUDE_CONFIG_DIR": "/p/.claude-solo"], unset: ["CODEX_HOME"]))
  }

  @Test func appsOwnToolWithoutTheProfileFails() {
    #expect(parse(["solo", "codex"]) == .fail("twinkle: Codex has no solo profile."))
    #expect(parse(["solo", "Codex", "--help"]) == .fail("twinkle: Codex has no solo profile."))
  }

  @Test func appsOwnToolGivenAsAPathWithoutTheProfileFails() {
    #expect(parse(["solo", "/opt/homebrew/bin/codex"]) == .fail("twinkle: Codex has no solo profile."))
  }

  @Test func appsOwnToolWithTheProfileRuns() {
    guard case .run(let command, _, _) = parse(["solo", "claude"]) else {
      Issue.record("expected a run")
      return
    }
    #expect(command == ["claude"])
  }
}

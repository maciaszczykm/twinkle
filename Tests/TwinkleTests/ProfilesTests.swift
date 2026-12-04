import Testing

@testable import Twinkle

@Suite struct ProfilesTests {
  @Test(arguments: ["work", "client-2", "a", String(repeating: "a", count: 32)])
  func acceptsNames(_ name: String) {
    #expect(isValidProfileName(name))
  }

  @Test(arguments: [
    "", "Work", "2fast", "-dash", "two words", "under_score", "ąę", String(repeating: "a", count: 33),
  ])
  func rejectsMalformedNames(_ name: String) {
    #expect(!isValidProfileName(name))
  }

  // The default profile has no suffix, and these two are commands of the command line tool.
  @Test(arguments: ["default", "profiles", "shell-init"])
  func rejectsReservedNames(_ name: String) {
    #expect(!isValidProfileName(name))
  }

  @Test func namedProfileUsesSuffixedFolders() {
    let claude = apps.first { $0.kind == .claude }!
    let made = profile(named: "work", of: claude)
    #expect(made.configDir == "\(home)/.claude-work")
    #expect(made.dataDir == "\(home)/Library/Application Support/Claude-Work")
    #expect(!made.isDefault)
  }

  @Test func givenFoldersWinOverTheUsualOnes() {
    let codex = apps.first { $0.kind == .codex }!
    let made = profile(named: "work", of: codex, configDir: "/tmp/config", dataDir: "/tmp/data")
    #expect(made.configDir == "/tmp/config")
    #expect(made.dataDir == "/tmp/data")
  }
}

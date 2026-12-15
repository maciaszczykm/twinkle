import Foundation
import Testing

@testable import Twinkle

@Suite struct ProfilesTests {
  @Test(arguments: ["work", "client-2", "a-b", "a", String(repeating: "a", count: 32)])
  func acceptsNames(_ name: String) {
    #expect(isValidProfileName(name))
  }

  @Test(arguments: [
    "", "Work", "2fast", "-dash", "work-", "a-", "a--", "two words", "under_score", "ąę",
    String(repeating: "a", count: 33),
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

  /// A home folder with profiles of Claude in it, and things that are not.
  func makeHome() throws -> Scratch {
    let scratch = Scratch()
    let fileManager = FileManager.default
    func folder(_ path: String) throws {
      try fileManager.createDirectory(atPath: "\(scratch.path)/\(path)", withIntermediateDirectories: true)
    }
    try folder(".claude-work")
    try folder("Library/Application Support/Claude-Client")
    try folder("Library/Application Support/claude-work")  // spelled in lowercase on disk
    try folder(".claude-Bad_Name")
    try folder(".claude-bad-")
    try folder(".claude-default")
    fileManager.createFile(atPath: "\(scratch.path)/.claude-notes", contents: Data())
    try folder(".codex-other")
    return scratch
  }

  @Test func geminiIgnoresProfileFoldersAndCommandLineTools() throws {
    let scratch = Scratch()
    for path in [".gemini-work", "Library/Application Support/Gemini-Client"] {
      try FileManager.default.createDirectory(atPath: "\(scratch.path)/\(path)", withIntermediateDirectories: true)
    }
    let app = try #require(apps.first { $0.kind == .gemini })
    let found = profiles(of: app, in: scratch.path)
    #expect(found.map(\.name) == [defaultProfile])
    #expect(commandLineTool(of: app) == nil)
    #expect(environment(for: found[0], of: app).isEmpty)
    #expect(ProfileDraft(apps: ["Gemini"], sample: true).chosen.isEmpty)
    #expect(!sampleSections().filter { $0.id == "Gemini" }.canCreateProfiles)
  }

  @Test func profilesAreReadFromTheGivenHome() throws {
    let scratch = try makeHome()
    let claude = apps.first { $0.kind == .claude }!
    let found = profiles(of: claude, in: scratch.path)
    #expect(found.map(\.name) == [defaultProfile, "client", "work"])

    #expect(found[0].configDir == "\(scratch.path)/.claude")
    #expect(found[0].dataDir == "\(scratch.path)/Library/Application Support/Claude")

    // A profile with one folder gets the usual place for the other, and folders keep their spelling.
    #expect(found[1].configDir == "\(scratch.path)/.claude-client")
    #expect(found[1].dataDir == "\(scratch.path)/Library/Application Support/Claude-Client")
    #expect(found[2].configDir == "\(scratch.path)/.claude-work")
    #expect(found[2].dataDir == "\(scratch.path)/Library/Application Support/claude-work")
  }

  @Test func aProfileNamedForAHomeUsesThatHome() {
    let claude = apps.first { $0.kind == .claude }!
    let made = profile(named: "work", of: claude, in: "/somewhere")
    #expect(made.configDir == "/somewhere/.claude-work")
    #expect(made.dataDir == "/somewhere/Library/Application Support/Claude-Work")
  }

  @Test func aNewProfilesFoldersAreForTheirOwnerAlone() throws {
    let scratch = Scratch()
    let claude = apps.first { $0.kind == .claude }!
    let made = profile(named: "work", of: claude, in: scratch.path)
    try createFolders(of: made)
    for directory in [made.configDir, made.dataDir] {
      let mode = try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int
      #expect(mode == 0o700)
    }
  }

  @Test func theEnvironmentNamesTheProfilesFolders() {
    let claude = apps.first { $0.kind == .claude }!
    let codex = apps.first { $0.kind == .codex }!
    #expect(environment(for: profile(named: defaultProfile, of: claude), of: claude).isEmpty)
    let work = profile(named: "work", of: claude, in: "/h")
    #expect(environment(for: work, of: claude) == ["CLAUDE_CONFIG_DIR": "/h/.claude-work"])
    let other = profile(named: "work", of: codex, in: "/h")
    #expect(
      environment(for: other, of: codex) == [
        "CODEX_HOME": "/h/.codex-work",
        "CODEX_ELECTRON_USER_DATA_PATH": "/h/Library/Application Support/Codex-Work",
      ])
  }
}

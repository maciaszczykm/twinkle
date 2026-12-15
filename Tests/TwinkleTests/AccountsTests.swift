import Foundation
import Testing

@testable import Twinkle

@Suite struct AccountsTests {
  let now = Date().timeIntervalSince1970 * 1000  // Claude's readings are stamped in milliseconds

  @Test func wordsTurnsIdentifiersIntoTitles() {
    #expect(words("team_standard") == "Team Standard")
    #expect(words("pro") == "Pro")
  }

  // MARK: Numbers no limit can have, which must not crash what draws them

  @Test(arguments: [(1e300, 999.0), (-1e300, 0.0), (104.0, 104.0), (Double.nan, 0.0), (Double.infinity, 0.0)])
  func aPercentageIsKeptWithinBounds(read: Double, shown: Double) {
    #expect(UsageWindow(label: "5h", percent: read).percent == shown)
    #expect(UsageWindow(minutes: 300, percent: read, resetsAt: Date().addingTimeInterval(60)).percent == shown)
  }

  @Test(arguments: [0.0, -1.0, Double.nan, Double.infinity])
  func invalidDurationsHaveNoPace(length: Double) {
    let window = UsageWindow(label: "Week", percent: 5, resetsAt: Date(), length: length)
    #expect(window.passed() == nil)
  }

  @Test(arguments: [Int.max, Int.min, -300])
  func anImpossibleWindowLengthIsTreatedAsUnknown(minutes: Int) {
    let window = UsageWindow(minutes: minutes, percent: 5, resetsAt: nil)
    #expect(window.length == nil)
    #expect(window.label == "0h")
  }

  @Test func aResetTimeYearsAwayIsTreatedAsUnknown() {
    let far = Date(timeIntervalSince1970: 1e300)
    for window in [
      UsageWindow(minutes: 300, percent: 5, resetsAt: far),
      UsageWindow(label: "5h", percent: 5, resetsAt: far, length: 18000),
    ] {
      #expect(window.resetsAt == nil)
      #expect(window.timeLeft() == nil)
      #expect(window.percent == 5)
    }
  }

  // MARK: Claude

  @Test func claudeAccountReadsEmailAndPlan() {
    let scratch = Scratch()
    let config = scratch.write(
      [
        "oauthAccount": [
          "emailAddress": "alex@example.com", "organizationType": "claude_max",
          "organizationRateLimitTier": "default_claude_max_5x",
        ]
      ], to: "claude.json")
    let account = claudeAccount(configFile: config, dataDir: scratch.path)
    #expect(account.email == "alex@example.com")
    #expect(account.plan == "Max 5x")
    #expect(account.signedIn)
    #expect(!account.desktopSignedIn)
    #expect(account.usage.isEmpty)
  }

  @Test(
    arguments: [
      (["organizationType": "claude_max", "organizationRateLimitTier": "default_claude_max_5x"], "Max 5x"),
      (["seatTier": "team_standard", "organizationRateLimitTier": "default_claude_max_5x"], "Team 5x"),
      (["organizationRateLimitTier": "default_claude_max_20x"], "20x"),
      (["organizationType": "claude_pro", "organizationRateLimitTier": "default_claude_pro"], "Pro"),
      (["organizationType": "claude_team", "seatTier": "enterprise_x"], "Team"),
    ] as [([String: String], String)])
  func claudeAccountPlanWording(fields: [String: String], plan: String) {
    let scratch = Scratch()
    let config = scratch.write(["oauthAccount": fields.merging(["emailAddress": "a@example.com"]) { $1 }], to: "c.json")
    #expect(claudeAccount(configFile: config, dataDir: scratch.path).plan == plan)
  }

  @Test func claudeAccountFallsBackToTheSeatForItsPlan() {
    let scratch = Scratch()
    let config = scratch.write(
      ["oauthAccount": ["emailAddress": "alex@example.org", "seatTier": "team_standard"]], to: "claude.json")
    #expect(claudeAccount(configFile: config, dataDir: scratch.path).plan == "Team")
  }

  @Test func claudeAccountKnowsADesktopSignInWithoutReadingIt() {
    let scratch = Scratch()
    scratch.write(["oauth:tokenCacheV2": "not looked at"], to: "config.json")
    let account = claudeAccount(configFile: "\(scratch.path)/missing.json", dataDir: scratch.path)
    #expect(account.desktopSignedIn)
    #expect(account.signedIn)
    #expect(account.email == nil)
    #expect(account.plan == nil)
  }

  @Test func claudeAccountWithNoFilesIsSignedOut() {
    let scratch = Scratch()
    let account = claudeAccount(configFile: "\(scratch.path)/missing.json", dataDir: scratch.path)
    #expect(!account.signedIn)
  }

  @Test func claudeUsageTakesTheLastReading() throws {
    let scratch = Scratch()
    scratch.write(
      [
        "samples": [
          ["t": now - 120_000, "u": ["fh": 10.0, "sd": 20.0]],
          ["t": now - 60_000, "u": ["fh": 42.0, "sd": 27.0]],
        ]
      ], to: "plan-usage-history.json")
    let usage = try #require(claudeUsage(dataDir: scratch.path))
    #expect(usage.windows.map(\.label) == ["5h", "Week"])
    #expect(usage.windows.map(\.percent) == [42, 27])
    #expect(abs(usage.asOf.timeIntervalSinceNow + 60) < 5)
  }

  // The reading has no reset times, so one older than its window says nothing about now.
  @Test func claudeUsageDropsAReadingOlderThanItsWindow() throws {
    let scratch = Scratch()
    let sixHours = 6.0 * 3600 * 1000
    scratch.write(["samples": [["t": now - sixHours, "u": ["fh": 42.0, "sd": 27.0]]]], to: "plan-usage-history.json")
    let usage = try #require(claudeUsage(dataDir: scratch.path))
    #expect(usage.windows.map(\.label) == ["Week"])

    let eightDays = 8.0 * 86400 * 1000
    scratch.write(["samples": [["t": now - eightDays, "u": ["fh": 42.0, "sd": 27.0]]]], to: "plan-usage-history.json")
    #expect(claudeUsage(dataDir: scratch.path) == nil)
  }

  // MARK: Codex

  @Test func jwtClaimsDecodesThePayload() {
    let claims = jwtClaims(token(["email": "alex@example.com", "n": 7]))
    #expect(claims?["email"] as? String == "alex@example.com")
    #expect(claims?["n"] as? Int == 7)
  }

  @Test(arguments: ["", "onepart", "a.!!!.c"])
  func jwtClaimsRejectsWhatIsNotAToken(_ text: String) {
    #expect(jwtClaims(text) == nil)
  }

  @Test(arguments: [("plus", "Plus"), ("pro", "Pro"), ("self_serve_business_usage_based", "Business")])
  func codexAccountReadsEmailAndPlan(planType: String, shown: String) {
    let scratch = Scratch()
    let idToken = token([
      "email": "alex@example.com", "https://api.openai.com/auth": ["chatgpt_plan_type": planType],
    ])
    scratch.write(["tokens": ["id_token": idToken]], to: "auth.json")
    let account = codexAccount(home: scratch.path)
    #expect(account.email == "alex@example.com")
    #expect(account.plan == shown)
    #expect(account.usage.isEmpty)
  }

  @Test func codexAccountWithNoSignInIsSignedOut() {
    let scratch = Scratch()
    #expect(!codexAccount(home: scratch.path).signedIn)
  }

  /// A home folder that looks signed in, so the fetch gets as far as starting Codex.
  func signedInHome(_ scratch: Scratch) -> String {
    scratch.write(["tokens": [:]], to: "auth.json")
    return scratch.path
  }

  @Test func codexIsToldTheVersionAsking() throws {
    let first = try #require(codexRequests(version: "9.8.7").first)
    let request = try #require(JSONSerialization.jsonObject(with: Data(first.utf8)) as? [String: Any])
    let client = (request["params"] as? [String: Any])?["clientInfo"] as? [String: Any]
    #expect(client?["name"] as? String == "twinkle")
    #expect(client?["version"] as? String == "9.8.7")
  }

  @Test func fetchCodexUsageSurvivesACodexThatExitsAtOnce() {
    let scratch = Scratch()
    // Writing to a process that has already gone must fail quietly, not end this one with SIGPIPE.
    for _ in 0..<5 { #expect(fetchCodexUsage(home: signedInHome(scratch), binary: "/usr/bin/true") == nil) }
  }

  @Test func fetchCodexUsageWithoutASignInStartsNothing() {
    let scratch = Scratch()
    let marker = "\(scratch.path)/started"
    let fake = scratch.path + "/codex"
    try! "#!/bin/sh\ntouch '\(marker)'\n".write(toFile: fake, atomically: true, encoding: .utf8)
    try! FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake)
    #expect(fetchCodexUsage(home: scratch.path, binary: fake) == nil)
    #expect(!FileManager.default.fileExists(atPath: marker))
    #expect(fetchCodexUsage(home: scratch.path, binary: nil) == nil)
  }

  @Test func fetchCodexUsageReadsTheWindowsFromAFakeCodex() throws {
    let scratch = Scratch()
    let reset = Int(Date().addingTimeInterval(3600).timeIntervalSince1970)
    let reply =
      #"{"id":2,"result":{"rateLimits":{"primary":{"usedPercent":12.5,"windowDurationMins":300,"resetsAt":\#(reset)},"#
      + #""secondary":{"usedPercent":40.0,"windowDurationMins":10080,"resetsAt":\#(reset)}}}}"#
    let tools = Scratch()
    let fake = tools.path + "/codex"
    // Takes the three requests, then answers the last one.
    try "#!/bin/sh\nread a; read b; read c\necho '\(reply)'\nsleep 5\n".write(
      toFile: fake, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fake)
    let windows = try #require(fetchCodexUsage(home: signedInHome(scratch), binary: fake))
    #expect(windows.map(\.label) == ["5h", "Week"])
    #expect(windows.map(\.percent) == [12.5, 40])
  }

  // MARK: Codex session logs

  @Test func newestFilesListsTheNewestFirstAndSkipsOtherFiles() throws {
    let scratch = Scratch()
    let fileManager = FileManager.default
    for (day, names) in [("2026/12/03", ["a.jsonl", "b.jsonl", "notes.txt"]), ("2026/11/30", ["c.jsonl"])] {
      try fileManager.createDirectory(atPath: "\(scratch.path)/sessions/\(day)", withIntermediateDirectories: true)
      for name in names { fileManager.createFile(atPath: "\(scratch.path)/sessions/\(day)/\(name)", contents: Data()) }
    }
    let root = "\(scratch.path)/sessions"
    let all = newestFiles(in: root, depth: 3, limit: 10).map { String($0.dropFirst(root.count + 1)) }
    #expect(all == ["2026/12/03/b.jsonl", "2026/12/03/a.jsonl", "2026/11/30/c.jsonl"])
    #expect(newestFiles(in: root, depth: 3, limit: 2).count == 2)
    #expect(newestFiles(in: root, depth: 3, limit: 2).first == "\(root)/2026/12/03/b.jsonl")
  }

  /// Writes a Codex session log, one JSON line each, and returns the home folder.
  func sessionHome(_ scratch: Scratch, lines: [String]) throws -> String {
    let folder = "\(scratch.path)/sessions/2026/12/03"
    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    try (lines.joined(separator: "\n") + "\n").write(
      toFile: "\(folder)/rollout.jsonl", atomically: true, encoding: .utf8)
    return scratch.path
  }

  @Test func codexRateLimitsTakesTheLastOneLogged() throws {
    let scratch = Scratch()
    let home = try sessionHome(
      scratch,
      lines: [
        #"{"rate_limits":{"primary":{"used_percent":10.0}}}"#,
        #"{"type":"event_msg","payload":{"info":{},"rate_limits":{"primary":{"used_percent":55.0}}}}"#,
        #"{"type":"other"}"#,
      ])
    let found = try #require(codexRateLimits(home: home))
    #expect((found.limits["primary"] as? [String: Any])?["used_percent"] as? Double == 55)
  }

  @Test func codexRateLimitsIsNilWhenNothingWasLogged() throws {
    let scratch = Scratch()
    let home = try sessionHome(scratch, lines: [#"{"type":"other"}"#])
    #expect(codexRateLimits(home: home) == nil)
    #expect(codexRateLimits(home: "\(scratch.path)/missing") == nil)
  }

  @Test func codexAccountFallsBackToTheLoggedLimits() throws {
    let scratch = Scratch()
    let reset = Date().addingTimeInterval(3600).timeIntervalSince1970
    let line =
      #"{"payload":{"rate_limits":{"primary":{"used_percent":33.0,"window_minutes":300,"resets_at":\#(reset)},"#
      + #""secondary":{"used_percent":8.0,"window_minutes":10080,"resets_at":\#(reset)}}}}"#
    let home = try sessionHome(scratch, lines: [line])
    let account = codexAccount(home: home)
    #expect(account.usage.map(\.label) == ["5h", "Week"])
    #expect(account.usage.map(\.percent) == [33, 8])
    #expect(account.usageAsOf != nil)
  }

  // MARK: Usage windows

  @Test func usageWindowIsNamedByItsLength() {
    let later = Date().addingTimeInterval(3600)
    #expect(UsageWindow(minutes: 300, percent: 1, resetsAt: later).label == "5h")
    #expect(UsageWindow(minutes: 10080, percent: 1, resetsAt: later).label == "Week")
    #expect(UsageWindow(minutes: 120, percent: 1, resetsAt: later).label == "2h")
  }

  @Test func usageWindowThatHasResetIsEmptyAgain() {
    let past = UsageWindow(minutes: 300, percent: 88, resetsAt: Date().addingTimeInterval(-60))
    #expect(past.percent == 0)
    #expect(past.resetsAt == nil)

    let unknown = UsageWindow(minutes: 300, percent: 88, resetsAt: nil)
    #expect(unknown.percent == 88)
    #expect(unknown.caption == nil)
    #expect(unknown.passed() == nil)

    let coming = UsageWindow(minutes: 300, percent: 88, resetsAt: Date().addingTimeInterval(60))
    #expect(coming.percent == 88)
    #expect(coming.resetsAt != nil)
  }

  @Test func aWindowWithAResetTimeKnowsHowMuchOfItHasPassed() {
    let now = Date()
    let fiveHours = UsageWindow(minutes: 300, percent: 18, resetsAt: now.addingTimeInterval(3 * 3600))
    #expect(abs((fiveHours.passed(at: now) ?? 0) - 0.4) < 0.001)
    #expect(fiveHours.aheadOfPace(at: now) == false)
    let week = UsageWindow(minutes: 10080, percent: 61, resetsAt: now.addingTimeInterval(4 * 86400))
    #expect(week.aheadOfPace(at: now) == true)
    // A reset further away than the window is long counts as none of it passed.
    let odd = UsageWindow(minutes: 300, percent: 5, resetsAt: now.addingTimeInterval(9 * 3600))
    #expect(odd.passed(at: now) == 0)
  }

  @Test func aWindowWithoutAResetTimeHasNoPace() {
    let saved = UsageWindow(label: "5h", percent: 42)
    #expect(saved.passed() == nil)
    #expect(saved.aheadOfPace() == nil)
    #expect(saved.timeLeft() == nil)
  }
}

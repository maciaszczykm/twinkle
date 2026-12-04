import Foundation
import Testing

@testable import Twinkle

@Suite struct AccountsTests {
  let now = Date().timeIntervalSince1970 * 1000  // Claude's readings are stamped in milliseconds

  @Test func wordsTurnsIdentifiersIntoTitles() {
    #expect(words("team_standard") == "Team Standard")
    #expect(words("pro") == "Pro")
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
    #expect(unknown.percent == 0)

    let coming = UsageWindow(minutes: 300, percent: 88, resetsAt: Date().addingTimeInterval(60))
    #expect(coming.percent == 88)
    #expect(coming.resetsAt != nil)
  }
}

import Foundation
import Testing

@testable import Twinkle

/// Claude's two readings together: the desktop app's saved one and the one Claude Code caches.
@Suite struct ClaudeCachedUsageTests {
  let now = Date()
  let hour: TimeInterval = 3600
  let day: TimeInterval = 86400

  func milliseconds(ago: TimeInterval) -> Double { (now.timeIntervalSince1970 - ago) * 1000 }

  /// A reset time as Claude Code writes it, with microseconds and an offset.
  func stamp(in seconds: TimeInterval) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'.830976+00:00'"
    return formatter.string(from: now.addingTimeInterval(seconds))
  }

  func limit(_ percent: Double, resetsIn: TimeInterval?) -> [String: Any] {
    ["utilization": percent, "resets_at": resetsIn.map { stamp(in: $0) as Any } ?? NSNull()]
  }

  /// Writes an account file holding a cached reading, and returns its path.
  func config(_ scratch: Scratch, fetched ago: TimeInterval, _ utilization: [String: Any], account: String = "a")
    -> String
  {
    scratch.write(
      [
        "oauthAccount": ["emailAddress": "alex@example.com", "accountUuid": "a", "organizationUuid": "org-a"],
        "cachedUsageUtilization": [
          "fetchedAtMs": milliseconds(ago: ago), "accountUuid": account, "utilization": utilization,
        ],
      ], to: "claude.json")
  }

  func sample(_ scratch: Scratch, ago: TimeInterval, fiveHour: Double, week: Double, org: String = "org-a") {
    scratch.write(
      ["samples": [["t": milliseconds(ago: ago), "org": org, "u": ["fh": fiveHour, "sd": week]]]],
      to: "plan-usage-history.json")
  }

  func usage(_ scratch: Scratch, _ configFile: String) -> [UsageWindow] {
    claudeAccount(configFile: configFile, dataDir: scratch.path).usage
  }

  @Test func theCachedReadingGivesResetTimesAndAPace() throws {
    let scratch = Scratch()
    let file = config(
      scratch, fetched: 60,
      ["five_hour": limit(44, resetsIn: 3 * hour), "seven_day": limit(7, resetsIn: 4 * day)])
    let windows = usage(scratch, file)
    #expect(windows.map(\.label) == ["5h", "Week"])
    #expect(windows.map(\.percent) == [44, 7])
    let reset = try #require(windows.first?.resetsAt)
    #expect(abs(reset.timeIntervalSince(now) - 3 * hour) < 5)
    #expect(abs((windows[0].passed(at: now) ?? 0) - 0.4) < 0.001)
  }

  @Test func aNewerDesktopReadingKeepsTheCachedResetTimes() {
    let scratch = Scratch()
    let file = config(
      scratch, fetched: hour, ["five_hour": limit(44, resetsIn: 3 * hour), "seven_day": limit(7, resetsIn: 4 * day)])
    sample(scratch, ago: 60, fiveHour: 51, week: 9)
    let windows = usage(scratch, file)
    #expect(windows.map(\.percent) == [51, 9])
    #expect(windows.allSatisfy { $0.resetsAt != nil })
  }

  @Test func aNewerCachedReadingWinsOverTheDesktopOne() {
    let scratch = Scratch()
    let file = config(
      scratch, fetched: 60, ["five_hour": limit(44, resetsIn: 3 * hour), "seven_day": limit(7, resetsIn: 4 * day)])
    sample(scratch, ago: hour, fiveHour: 30, week: 5)
    #expect(usage(scratch, file).map(\.percent) == [44, 7])
  }

  // The 5-hour window began two hours ago; a reading from three hours ago was of the one before.
  @Test func aDesktopReadingFromBeforeTheWindowBeganIsNotShown() {
    let scratch = Scratch()
    let file = config(scratch, fetched: hour, ["five_hour": limit(12, resetsIn: 3 * hour)])
    sample(scratch, ago: 3 * hour, fiveHour: 82, week: 22)
    #expect(usage(scratch, file).first { $0.label == "5h" }?.percent == 12)
  }

  @Test func aReadingOfAWindowThatHasResetIsDropped() {
    let scratch = Scratch()
    let file = config(
      scratch, fetched: 2 * hour, ["five_hour": limit(80, resetsIn: -hour), "seven_day": limit(7, resetsIn: 4 * day)])
    sample(scratch, ago: 2 * hour, fiveHour: 82, week: 7)
    #expect(usage(scratch, file).map(\.label) == ["Week"])
  }

  @Test func aDesktopReadingSinceTheResetIsShownWithoutAResetTime() {
    let scratch = Scratch()
    let file = config(scratch, fetched: 2 * hour, ["five_hour": limit(80, resetsIn: -hour)])
    sample(scratch, ago: 60, fiveHour: 3, week: 7)
    let fiveHour = usage(scratch, file).first { $0.label == "5h" }
    #expect(fiveHour?.percent == 3)
    #expect(fiveHour?.resetsAt == nil)
  }

  // With nothing used there is no window running, and so no reset time.
  @Test func aCachedLimitWithNoResetTimeLastsAsLongAsItsWindow() {
    let scratch = Scratch()
    var file = config(scratch, fetched: hour, ["five_hour": limit(0, resetsIn: nil)])
    #expect(usage(scratch, file).map(\.percent) == [0])
    file = config(scratch, fetched: 6 * hour, ["five_hour": limit(0, resetsIn: nil)])
    #expect(usage(scratch, file).isEmpty)
  }

  @Test func theCachedReadingOfAnotherAccountIsIgnored() {
    let scratch = Scratch()
    let file = config(scratch, fetched: 60, ["five_hour": limit(44, resetsIn: 3 * hour)], account: "someone else")
    #expect(usage(scratch, file).isEmpty)
  }

  @Test func aDesktopReadingOfAnotherOrganisationIsLeftAsItIs() {
    let scratch = Scratch()
    let file = config(scratch, fetched: 60, ["five_hour": limit(44, resetsIn: 3 * hour)])
    sample(scratch, ago: 120, fiveHour: 30, week: 5, org: "org-b")
    let windows = usage(scratch, file)
    #expect(windows.map(\.percent) == [30, 5])
    #expect(windows.allSatisfy { $0.resetsAt == nil })
  }

  func scoped(_ name: String, _ percent: Double, resetsIn: TimeInterval) -> [String: Any] {
    [
      "kind": "weekly_scoped", "percent": percent, "resets_at": stamp(in: resetsIn),
      "scope": ["model": ["display_name": name]],
    ]
  }

  @Test func aModelsOwnWeeklyLimitFollowsTheOthers() throws {
    let scratch = Scratch()
    let file = config(
      scratch, fetched: 60,
      [
        "seven_day": limit(7, resetsIn: 4 * day),
        "limits": [["kind": "weekly_all", "percent": 7], scoped("Fable", 51, resetsIn: 4 * day)],
      ])
    let windows = usage(scratch, file)
    #expect(windows.map(\.model) == [nil, "Fable"])
    #expect(windows.map(\.percent) == [7, 51])
    let own = try #require(windows.last)
    #expect(own.isWeek)
    #expect(own.passed(at: now) != nil)
    #expect(own.id != windows[0].id)
  }

  @Test func aModelsLimitThatHasResetIsDropped() {
    let scratch = Scratch()
    let file = config(scratch, fetched: day, ["limits": [scoped("Fable", 51, resetsIn: -hour)]])
    #expect(usage(scratch, file).isEmpty)
  }

  // A model's limit holds back that model only, so it gets no column and does not tint the row.
  @Test func aModelsLimitStaysOutOfTheColumnsAndTheTint() throws {
    var account = Account(email: "alex@example.com")
    account.usage = [UsageWindow(label: "Week", percent: 95, model: "Fable")]
    let row = Row(
      id: "Claude Default", app: apps[0], profile: profile(named: "default", of: apps[0], in: "/nowhere"),
      account: account, running: true, hasDesktopApp: true)
    #expect(usageColumns([row]) == UsageColumns(short: false, week: false))
    #expect(row.account.overallUsage.isEmpty)
  }
}

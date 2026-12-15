import Foundation
import Testing

@testable import Twinkle

@Suite struct PanelModelTests {
  func row(_ id: String) -> Row {
    let app = apps[0]
    return Row(
      id: id, app: app, profile: profile(named: "work", of: app), account: Account(), running: false,
      hasDesktopApp: true)
  }

  @Test func favouritesAreListedFirstInTheirUsualOrder() {
    let sections = [
      PanelSection(id: "Claude", icon: nil, rows: [row("a"), row("b")]),
      PanelSection(id: "Codex", icon: nil, rows: [row("c"), row("d")]),
    ]
    #expect(listed(sections, starred: []).map(\.row.id) == ["a", "b", "c", "d"])
    #expect(listed(sections, starred: ["d", "b"]).map(\.row.id) == ["b", "d", "a", "c"])
    // A favourite whose profile is gone changes nothing.
    #expect(listed(sections, starred: ["gone"]).map(\.row.id) == ["a", "b", "c", "d"])
  }

  @Test func defaultProfilesLeadAndSearchKeepsPinsInTheirGroup() {
    let sections = sampleSections()
    let pinned = ["Codex Work", "Codex Default"]
    #expect(
      listed(sections, starred: pinned).map(\.row.id) == [
        "Codex Default", "Claude Default", "Gemini Default", "Codex Work", "Claude Work",
      ])
    #expect(listed(sections, starred: pinned, query: " STUDIO ").map(\.row.id) == ["Codex Work", "Claude Work"])
    #expect(listed(sections, starred: [], query: "no match").isEmpty)
  }

  @Test func driftStartsAfterSelectionAndSettlesBeforeTheDemoEnds() {
    for i in DriftDrawing.offsets.indices {
      #expect(DriftDrawing(percent: 42, time: 0.35).progress(i) == 0)
      #expect((0..<1).contains(DriftDrawing(percent: 42, time: 0.8).progress(i)))
      #expect(DriftDrawing(percent: 42, time: 1.54 - 0.16).progress(i) == 1)
    }
  }

  @Test func crestReturnsToRest() {
    for i in CrestDrawing.heights.indices {
      let height = CrestDrawing.heights[i]
      #expect(CrestDrawing(time: 0).height(i) == height)
      #expect(CrestDrawing(time: 1.03).height(i) == height)
      #expect(CrestDrawing(time: Double(i) * 0.055 + 0.295).height(i) > height)
    }
  }

  @Test func aUsageColumnIsShownOnlyWhenSomeRowHasThatLimit() {
    func row(_ windows: [UsageWindow]) -> Row {
      Row(
        id: "a", app: apps[0], profile: profile(named: "work", of: apps[0]), account: Account(usage: windows),
        running: false, hasDesktopApp: true)
    }
    let short = UsageWindow(label: "5h", percent: 1)
    let week = UsageWindow(label: "Week", percent: 1)
    #expect(usageColumns([row([short, week]), row([week])]) == UsageColumns(short: true, week: true))
    #expect(usageColumns([row([week]), row([])]) == UsageColumns(short: false, week: true))
    #expect(usageColumns([row([short])]) == UsageColumns(short: true, week: false))
    #expect(usageColumns([row([])]) == UsageColumns(short: false, week: false))
  }

  @Test func warnAtDisplayedNinetyPercent() {
    #expect(!Palette.warning(89.49))
    #expect(Palette.warning(89.5))
    #expect(Palette.warning(110))
  }

  @Test(arguments: [
    ("client", "client"), ("My Client_2", "my-client-2"), ("9lives", "lives"), ("-x", "x"), ("zażółć", "za"),
    ("a!b@c", "abc"), (String(repeating: "a", count: 40), String(repeating: "a", count: 32)),
  ])
  func draftKeepsOnlyWhatANameMayHold(typed: String, kept: String) {
    var draft = ProfileDraft(name: "", apps: [])
    draft.type(typed)
    #expect(draft.name == kept)
  }

  @Test func aDraftEndingInAHyphenIsNotReadyUntilAnotherLetterIsTyped() {
    var draft = ProfileDraft(name: "", apps: apps.filter(isAvailable).map(\.name))
    draft.type("client-")
    #expect(draft.name == "client-")
    #expect(draft.problem != nil)
    #expect(!draft.ready)
    draft.type("2")
    #expect(draft.name == "client-2")
    #expect(draft.problem != "A name cannot end with a hyphen")
  }

  @Test func typingTurnsSpacesAndUnderscoresIntoHyphens() {
    var draft = ProfileDraft(name: "", apps: [])
    draft.type("my big_client")
    #expect(draft.name == "my-big-client")
  }

  @Test func typingClearsAnEarlierFailure() {
    var draft = ProfileDraft(name: "a", apps: [], failure: "Disk full")
    #expect(draft.problem == "Disk full")
    draft.type("b")
    #expect(draft.failure == nil)
  }

  @Test func anEmptyDraftIsNeitherWrongNorReady() {
    let draft = ProfileDraft(name: "", apps: [])
    #expect(draft.problem == nil)
    #expect(!draft.ready)
  }
}

@Suite struct SettingsTests {
  @Test func settingsAreCarriedOverOnceAndNeverOverALaterChoice() {
    let name = "twinkle-tests-" + UUID().uuidString
    let former = "twinkle-tests-former-" + UUID().uuidString
    let made = UserDefaults(suiteName: name)!
    defer {
      made.removePersistentDomain(forName: name)
      made.removePersistentDomain(forName: former)
    }
    made.setPersistentDomain(["Favourites": ["Claude Work"], "Language": "pl"], forName: former)
    made.set("en", forKey: "Language")  // chosen since

    carryOverSettings(into: made, identifier: "io.example.twinkle", from: former)
    #expect(made.stringArray(forKey: "Favourites") == ["Claude Work"])
    #expect(made.string(forKey: "Language") == "en")

    // A second start copies nothing, even a setting since removed.
    made.removeObject(forKey: "Favourites")
    carryOverSettings(into: made, identifier: "io.example.twinkle", from: former)
    #expect(made.stringArray(forKey: "Favourites") == nil)
  }

  @Test func theCommandLineCarriesNothingOver() {
    let name = "twinkle-tests-" + UUID().uuidString
    let former = "twinkle-tests-former-" + UUID().uuidString
    let made = UserDefaults(suiteName: name)!
    defer {
      made.removePersistentDomain(forName: name)
      made.removePersistentDomain(forName: former)
    }
    made.setPersistentDomain(["Language": "pl"], forName: former)
    carryOverSettings(into: made, identifier: nil, from: former)
    #expect(made.string(forKey: "Language") == nil)
  }

  @Test func theMenuBarNamesTheProfilesTheSettingAsksFor() {
    let app = apps[0]
    let standard = profile(named: defaultProfile, of: app)
    let work = profile(named: "work", of: app)
    #expect(namedInMenuBar(standard, setting: .always) && namedInMenuBar(work, setting: .always))
    #expect(!namedInMenuBar(standard, setting: .notDefault) && namedInMenuBar(work, setting: .notDefault))
    #expect(!namedInMenuBar(standard, setting: .never) && !namedInMenuBar(work, setting: .never))
  }

  @Test func timesFollowTheMacsClock() {
    // Monday 7 December 2026, 14:05 where the test runs.
    let date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 14, minute: 5))!
    #expect(timeFormatter(day: true, inPolish: false, hours24: true).string(from: date) == "Mon 14:05")
    #expect(timeFormatter(day: true, inPolish: false, hours24: false).string(from: date) == "Mon 2:05 pm")
    #expect(timeFormatter(day: false, inPolish: false, hours24: false).string(from: date) == "2:05 pm")
    #expect(timeFormatter(day: true, inPolish: true, hours24: true).string(from: date) == "pon. 14:05")
    #expect(timeFormatter(day: false, inPolish: true, hours24: true).string(from: date) == "14:05")
  }

  @Test func theClockIsReadFromTheMacsRegion() {
    #expect(macUses24Hours(Locale(identifier: "pl_PL")))
    #expect(!macUses24Hours(Locale(identifier: "en_US")))
    var forced = Locale.Components(identifier: "en_US")
    forced.hourCycle = .zeroToTwentyThree
    #expect(macUses24Hours(Locale(components: forced)))
  }
}

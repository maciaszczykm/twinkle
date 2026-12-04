import Foundation
import Testing

@testable import Twinkle

/// These set the interface's language, which is one value for the whole process, so they run
/// one after another. Nothing outside this suite may depend on the language.
@Suite(.serialized) struct LanguageTests {
  func inLanguage(polish wanted: Bool, _ body: () -> Void) {
    let before = polish
    polish = wanted
    defer { polish = before }
    body()
  }

  @Test func textIsLookedUpByItsEnglish() {
    inLanguage(polish: false) { #expect(tr("Settings") == "Settings") }
    inLanguage(polish: true) { #expect(tr("Settings") == "Ustawienia") }
  }

  @Test func textWithNoTranslationStaysEnglish() {
    inLanguage(polish: true) { #expect(tr("Not in the table") == "Not in the table") }
  }

  @Test func everyTranslationSaysSomething() {
    for (english, polishText) in polishText {
      #expect(!polishText.trimmingCharacters(in: .whitespaces).isEmpty, "\(english) has an empty translation")
    }
  }

  @Test func theDefaultProfileIsNamedInTheLanguage() {
    let app = apps[0]
    let standard = profile(named: defaultProfile, of: app)
    inLanguage(polish: false) { #expect(standard.title == "Default") }
    inLanguage(polish: true) { #expect(standard.title == "Domyślny") }
    // A profile the user named keeps its name.
    inLanguage(polish: true) { #expect(profile(named: "work", of: app).title == "Work") }
  }

  @Test func aReservedNameIsRefusedInTheLanguage() {
    let draft = ProfileDraft(name: "default", apps: [])
    inLanguage(polish: false) { #expect(draft.problem == "Default is reserved. Pick another name.") }
    inLanguage(polish: true) { #expect(draft.problem == "Nazwa Default jest zastrzeżona. Wybierz inną.") }
    #expect(!draft.ready)
  }

  @Test func aTrailingHyphenIsRefusedInTheLanguage() {
    let draft = ProfileDraft(name: "work-", apps: [])
    inLanguage(polish: false) { #expect(draft.problem == "A name cannot end with a hyphen.") }
    inLanguage(polish: true) { #expect(draft.problem == "Nazwa nie może kończyć się łącznikiem.") }
    #expect(!draft.ready)
  }

  @Test func resetTimesAreWordedInTheLanguage() {
    let window = UsageWindow(minutes: 300, percent: 10, resetsAt: Date().addingTimeInterval(3600))
    inLanguage(polish: false) { #expect(window.caption?.hasPrefix("Resets ") == true) }
    inLanguage(polish: true) { #expect(window.caption?.hasPrefix("Odnowienie: ") == true) }
    let reset = UsageWindow(minutes: 300, percent: 10, resetsAt: nil)
    inLanguage(polish: true) { #expect(reset.caption == "Odnowiony") }
  }

  @Test func theFrontCardsUsageIsWordedInTheLanguage() {
    let now = Date()
    let fiveHours = UsageWindow(minutes: 300, percent: 18, resetsAt: now.addingTimeInterval(3 * 3600 + 60))
    let week = UsageWindow(minutes: 10080, percent: 61, resetsAt: now.addingTimeInterval(4 * 86400 + 60))
    inLanguage(polish: false) {
      #expect(fiveHours.title == "5 hours")
      #expect(week.title == "Week")
      #expect(fiveHours.resetNote(at: now) == "resets in 3h")
      #expect(fiveHours.paceNote(at: now) == "Under pace: 40% of the window has passed")
      #expect(week.paceNote(at: now) == "Ahead of pace: 43% of the week has passed")
    }
    inLanguage(polish: true) {
      #expect(fiveHours.title == "5 godz.")
      #expect(week.title == "Tydzień")
      #expect(fiveHours.resetNote(at: now) == "odnowienie za 3g")
      #expect(fiveHours.paceNote(at: now) == "Poniżej tempa: minęło 40% okna")
      #expect(week.paceNote(at: now) == "Powyżej tempa: minęło 43% tygodnia")
    }
    // Claude's saved reading has no reset times, so nothing is said about them.
    let saved = UsageWindow(label: "Week", percent: 27)
    #expect(saved.resetNote(at: now) == nil)
    #expect(saved.paceNote(at: now) == nil)
  }
}

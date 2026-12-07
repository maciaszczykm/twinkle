// The interface's language and its Polish text.

import AppKit

/// The language picked in the settings: "en", "pl", or nil to follow the Mac.
let languageKey = "Language"

var pickedLanguage: String? {
  let picked = UserDefaults.standard.string(forKey: languageKey)
  return ["en", "pl"].contains(picked ?? "") ? picked : nil
}

/// The interface's language: the one picked in the settings, else Polish where the Mac's
/// languages, or the language chosen for Twinkle in System Settings, put it before English.
/// `--lang pl|en` decides it for a snapshot.
func currentLanguage() -> String {
  if let flag = CommandLine.arguments.firstIndex(of: "--lang"), CommandLine.arguments.count > flag + 1 {
    return CommandLine.arguments[flag + 1] == "pl" ? "pl" : "en"
  }
  return pickedLanguage ?? Bundle.preferredLocalizations(from: ["en", "pl"]).first ?? "en"
}

/// Whether the interface is in Polish. Set again when the language is changed in the settings.
var polish = currentLanguage() == "pl"

/// The interface's text in Polish, by its English text. The command line stays in English.
let polishText: [String: String] = [
  "Default": "Domyślny",
  "Signed in": "Zalogowano",
  "Not signed in": "Nie zalogowano",
  "Sign in": "Zaloguj się",
  "Add to Favourites": "Dodaj do ulubionych",
  "Remove from Favourites": "Usuń z ulubionych",
  "Delete Profile…": "Usuń profil…",
  "New profile": "Nowy profil",
  "Name, such as client": "Nazwa, na przykład klient",
  "Create": "Utwórz",
  "Keeps its own sign-in and history. Sign in from a private browser window.":
    "Ma własne logowanie i historię. Zaloguj się w prywatnym oknie przeglądarki.",
  "Choose at least one app.": "Wybierz co najmniej jedną aplikację.",
  "A name cannot end with a hyphen.": "Nazwa nie może kończyć się łącznikiem.",
  "Settings": "Ustawienia",
  "Language": "Język",
  "Auto": "Auto",
  "Show app logos": "Pokazuj logo aplikacji",
  "In this panel, in place of the apps' names": "W tym panelu, zamiast nazw aplikacji",
  "Open at login": "Otwieraj po zalogowaniu",
  "Shortcut": "Skrót",
  "Opens this panel from any app": "Otwiera ten panel z każdej aplikacji",
  "Another app may be using it.": "Być może używa go inna aplikacja.",
  "Ask Codex for limits": "Pytaj Codex o limity",
  "Runs codex, which asks OpenAI. Off: the limits Codex last logged":
    "Uruchamia codex, który pyta OpenAI. Wyłączone: limity z ostatnich logów Codex",
  "Menu bar name": "Nazwa na pasku menu",
  "Which profiles the menu bar names while their window is in front":
    "Które profile pasek menu nazywa, gdy ich okno jest na wierzchu",
  "Always": "Zawsze",
  "Not Default": "Poza domyślnym",
  "Never": "Nigdy",
  "Not affiliated with Anthropic or OpenAI": "Niezwiązany z Anthropic ani OpenAI",
  "Claude and Codex are not installed.": "Claude i Codex nie są zainstalowane.",
  "Accounts": "Konta",
  "Switch to": "Przełącz na",
  "5h": "5 godz.",
  "Week": "Tydzień",
  "New Profile (⌘N)": "Nowy profil (⌘N)",
  "Cancel": "Anuluj",
  "Settings (⌘,)": "Ustawienia (⌘,)",
  "Close Settings": "Zamknij ustawienia",
  "Quit Twinkle": "Zakończ Twinkle",
  "Move to Trash": "Przenieś do Kosza",
  "Its sign-in, history and settings will be moved to the Trash.":
    "Jego logowanie, historia i ustawienia zostaną przeniesione do Kosza.",
  "Weekly": "Tydzień",
  "Reset": "Odnowiony",
  "reset": "odnowiony",
  "running": "uruchomiony",
  "not running": "nieuruchomiony",
  "sign in to Claude Code with this profile to see its email and plan":
    "zaloguj się w Claude Code tym profilem, aby zobaczyć jego e-mail i plan",
]

/// `english` in the interface's language.
func tr(_ english: String) -> String { polish ? polishText[english] ?? english : english }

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
  "Sign in using the command line": "Zaloguj się w terminalu",
  "Check that the app is installed": "Sprawdź, czy aplikacja jest zainstalowana",
  "Clear search": "Wyczyść wyszukiwanie",
  "Frontmost": "Na wierzchu",
  "Running": "W tle",
  "Closed": "Zamknięty",
  "CLI only": "Tylko terminal",
  "Open": "Otwórz",
  "Back": "Wstecz",
  "Preview": "Podgląd",
  "More": "Więcej",
  "Pin": "Przypnij",
  "Unpin": "Odepnij",
  "Quit": "Zakończ",
  "No reading": "Brak odczytu",
  "Updating…": "Odświeżanie…",
  "Awaiting data": "Czekam na dane",
  "Profile name": "Nazwa profilu",
  "Delete profile": "Usuwanie profilu",
  "Profile, app or email": "Profil, aplikacja lub adres e-mail",
  "No results": "Brak wyników",
  "Startup": "Uruchamianie",
  "Open panel": "Skrót do panelu",
  "Appearance and language": "Wygląd i język",
  "Profile in menu bar": "Profil na pasku menu",
  "Theme": "Motyw",
  "Light": "Jasny",
  "Dark": "Ciemny",
  "System": "Systemowy",
  "Data": "Dane",
  "Get limits via Codex": "Pobieraj limity przez Codex",
  "Codex contacts OpenAI for each profile": "Codex łączy się z OpenAI dla każdego profilu",
  "Only local Codex logs are used": "Tylko dane z lokalnych dzienników Codex",
  "Updated": "Odczyt",
  "Claude Code": "Claude Code",
  "Codex log": "Dziennik Codex",
  "Unknown reset time": "Nieznany termin odnowienia",
  "Install Claude, Codex or Gemini for Mac, or the Claude or Codex CLI":
    "Zainstaluj Claude, Codex lub Gemini na Maca albo narzędzie CLI Claude lub Codex",
  "No apps found": "Brak aplikacji",
  "Open the desktop app to sign in": "Otwórz aplikację, aby się zalogować",
  "No usage data for this profile yet": "Brak danych o użyciu dla tego profilu",
  "The shortcut is already in use. Choose another shortcut in the other app":
    "Skrót jest zajęty. Zmień go w drugiej aplikacji",
  "Try again": "Spróbuj ponownie",
  "Couldn’t open profile": "Nie udało się otworzyć profilu",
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
  "Keeps its own sign-in and history. Sign in from a private browser window":
    "Ma własne logowanie i historię. Zaloguj się w prywatnym oknie przeglądarki",
  "Choose at least one app": "Wybierz co najmniej jedną aplikację",
  "A name cannot end with a hyphen": "Nazwa nie może kończyć się łącznikiem",
  "Settings": "Ustawienia",
  "Language": "Język",
  "Auto": "Auto",
  "Show app logos": "Pokazuj logo aplikacji",
  "In this panel, in place of the apps' names": "W tym panelu, zamiast nazw aplikacji",
  "Open at login": "Otwieraj po zalogowaniu",
  "Shortcut": "Skrót",
  "Opens this panel from any app": "Otwiera ten panel z każdej aplikacji",
  "Another app may be using it": "Być może używa go inna aplikacja",
  "Ask Codex for limits": "Pytaj Codex o limity",
  "Runs codex, which asks OpenAI. Off: the limits Codex last logged":
    "Uruchamia codex, który pyta OpenAI. Wyłączone: limity z ostatnich logów Codex",
  "Menu bar name": "Nazwa na pasku menu",
  "Which profiles the menu bar names while their window is in front":
    "Które profile pasek menu nazywa, gdy ich okno jest na wierzchu",
  "Always": "Zawsze",
  "Except default": "Poza domyślnym",
  "Never": "Nigdy",
  "Not affiliated with Anthropic, OpenAI or Google": "Bez powiązań z Anthropic, OpenAI ani Google",
  "Claude and Codex are not installed": "Claude i Codex nie są zainstalowane",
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
  "Its sign-in, history and settings will be moved to the Trash":
    "Jego logowanie, historia i ustawienia zostaną przeniesione do Kosza",
  "Weekly": "Tydzień",
  "Reset": "Odnowiony",
  "reset": "odnowiony",
  "Reset complete": "Limit odnowiony",
  "running": "uruchomiony",
  "not running": "nieuruchomiony",
  "sign in to Claude Code with this profile to see its email and plan":
    "zaloguj się w Claude Code tym profilem, aby zobaczyć jego e-mail i plan",
]

/// `english` in the interface's language.
func tr(_ english: String) -> String { polish ? polishText[english] ?? english : english }

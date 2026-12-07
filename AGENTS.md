# Twinkle

A macOS menu bar app that lists Claude and Codex desktop app profiles. See `README.md` for what
it does and where its data comes from.

## Layout

- `Package.swift`: the Swift package; one executable target, `Twinkle`.
- `Sources/Twinkle/`: the app and the `twinkle` command line.
  - `main.swift`: the entry point; the only file with top-level statements.
  - `Language.swift`: the interface's language and its Polish text.
  - `Profiles.swift`: the apps, their profiles on disk, launching and running instances.
  - `Accounts.swift`: email, plan and usage, read from the apps' local files.
  - `PanelModel.swift`: rows, favourites, settings, time formats, and the things being created
    or deleted.
  - `Palette.swift`, `RowView.swift`, `PanelForms.swift`, `PanelView.swift`: the panel's views.
  - `Settings.swift`: carries settings over from the identifier used before 1.1.
  - `ViewState.swift`: `@ViewState`, used in views where SwiftUI code would use `@State`. That
    one is a macro whose plugin comes only with Xcode, so it does not build here.
  - `Motion.swift`: what moves in the panel: bars filling as it opens, lights that breathe. It
    is all still in snapshots and under Reduce Motion.
  - `MenuBarIcon.swift`: the menu bar item's image and its animation frames.
  - `Shortcut.swift`: the ⌃⌥T hot key that opens the panel from any app, when it is turned on.
  - `Switcher.swift`: the app delegate: what it keeps and how it starts. Its behaviour is in
    extensions: `Switcher+FrontProfile.swift` (the menu bar label), `Switcher+Panel.swift`
    (showing and redrawing the panel), `Switcher+Keys.swift` and `Switcher+Actions.swift`.
  - `CommandLine.swift`: the `twinkle <profile> ...` commands and zsh completion. What the
    arguments mean is worked out apart from acting on it, so that it can be tested.
  - `Snapshots.swift`: `--list`, `--snapshot` and `--snapshot-label`.
- `scripts/`: the security check and the drawing scripts: `icon.swift` draws the app icon (`swift scripts/icon.swift`),
  `social.swift` the social preview (`just social`), `demo.swift` joins the README's animation
  (`just demo`).
- `scripts/security.sh`: the security check (`just security`): no networking, access or refresh
  tokens or packages, no committed secrets, and gitleaks, actionlint and zizmor where installed.
- `SECURITY.md`: how to report a problem, and the ways Twinkle could be attacked. Keep it true
  when a change adds or removes one.
- `Tests/TwinkleTests/`: the tests.
- `justfile`: the chores: build, run, test, snapshots, release.
- `.github/workflows/ci.yml`: on every push and pull request, checks the style, runs the tests and
  builds the app, and checks that every version has release notes.
- `.github/workflows/security.yml`: on pull requests, on `main` and weekly, runs the security
  check with every scanner.
- `.github/workflows/release.yml`: on a version tag, publishes the release; see Releasing.
- `CHANGELOG.md`: what changed in each version; see Releasing.
- `build.sh`: `./build.sh <folder> [--universal]` runs `swift build`, wraps the binary into
  `Twinkle.app` in that folder and signs it ad hoc; `--universal` builds for Intel as well.
  Command Line Tools are enough; there is no Xcode project, though Xcode can open the folder as
  a package.
- `notes.sh`: `./notes.sh <version>` prints that version's section of `CHANGELOG.md`, the
  release's notes, and fails if there is none; `./notes.sh --check` fails if any tagged version
  or published GitHub release has none. `just release`, the Release workflow and CI all use it.
- `assets/AppIcon.icns`: the app icon.
- `assets/screenshot.png`: the panel's picture, used in the social preview and in pull requests.
- `assets/demo.png`: the animation of the panel shown in `README.md`.
- `assets/menubar.png`: the menu bar item's picture shown in `README.md`.
- `assets/social.png`: the repository's social preview, the picture shown when a link to it is shared.

## Build and check

The chores are recipes in the `justfile`; `just` lists them. They build a copy of the app into
`.build/app` and use that copy, never the one in `/Applications`: the `twinkle` on the PATH is
the installed release, so do not check a change with it.

- `just run` builds and opens this copy in place of the running Twinkle; `just stop` quits it and
  opens the installed one.
- `just format` puts the Swift code in the project's style, set in `.swift-format`: two spaces,
  lines up to 120 characters. Run it before committing; `just lint` checks without changing
  anything, and must pass.
- `just test` runs the tests. Run them after any change to what they cover, and add one for new
  logic that reads files, checks names or picks wording.
- `just snapshot <file.png> [--demo] [--logos] [--sample] [--dark] [--lang pl|en] [--draft [name]]
  [--settings [--dropdown menubar|language]] [--delete] [--hover <n>] [--front <n>]` renders the panel: `--draft`
  shows the new profile form with that name typed, `--settings` the settings, `--dropdown` with one of their
  menus open, `--delete` the delete confirmation, `--hover`
  the nth account's buttons, `--front` the nth account as the one in front, on the card (0 for
  none; `--sample` picks one itself), `--dark` a dark backdrop in place of the grey one.
- `just snapshot-label <file.png> [--sample] [--lang pl|en]` renders the menu bar item for every
  profile and its animation frames. With `--sample` it renders the picture for publishing
  instead: the item idle and with made-up profiles in front, on a light and a dark menu bar.
- `just list` prints the accounts as read.

The tests live in `Tests/TwinkleTests/` and use Swift Testing. They cover the parts with no
screen: profile names and folders, reading accounts and usage from files, asking Codex for its
limits (from a stand-in script), what the command line makes of its arguments, favourites order,
the new profile form's typing rules, and the Polish text. Tests that depend on the interface's
language belong in `LanguageTests`, which runs one test at a time because the language is one
value for the whole process. Nothing in the tests reads the real profile folders.

The panel and menu bar have no tests. Check their look from snapshots, and look at the picture.

## Releasing

Twinkle is installed with Homebrew from the tap `maciaszczykm/tap`, the repository
`maciaszczykm/homebrew-tap`. Its `Casks/twinkle.rb` downloads a release's zip, puts
`Twinkle.app` in `/Applications` and links the `twinkle` command. The app is signed ad hoc and not notarized, so the cask takes the
quarantine mark off it; keep that step, or macOS will refuse to open the app.

Every change a user would notice gets a line under Unreleased in `CHANGELOG.md`, in the same
change. Those lines become the release's notes.

No release goes out without notes. `just release` refuses when Unreleased is empty, the Release
workflow reads the notes with `notes.sh` before it builds and stops if there are none, and CI's
Release notes job runs `./notes.sh --check` (`just check-notes`) on every push and pull
request: every version tag must keep its section in the changelog, and every published GitHub
release must have a body. So do
not delete or rename a released version's section, and do not make a release by hand without
`--notes-file`. `just notes <version>` prints a version's notes.

`just release <version>` releases one, from a clean `main`: it runs the linter and the tests,
sets the version in `Info.plist`, dates the Unreleased section of the changelog, commits, tags
`v<version>` and pushes both. The Release workflow takes over from the tag: it builds the app
for Apple silicon and Intel, publishes the GitHub release with the zip and the notes, sets the
cask's `version` and `sha256` in the tap, installs that cask to check it, and pushes it there.
The push uses the `TAP_TOKEN` secret, a token that can write to the tap and nothing else; the
workflow stops before publishing anything if it is missing. Do not edit the cask's `version` or
`sha256` by hand; other changes to the cask are made in the tap. Release only when asked to.

## Keep the README and its pictures current

Do all of these as part of any change, not as a follow-up:

- **README.md:** update it whenever a change affects what it describes: features, requirements,
  install steps, command line forms, data sources, profile folders, settings, or the names and
  logos notice.
- **screenshot.png:** regenerate it whenever the panel's look or content changes (layout, colours,
  text, icons, rows, header, footer), then look at the result before finishing:

  ```bash
  just screenshot
  ```

  The recipe renders with `--sample --lang en`. `--sample` swaps in made-up accounts (emails,
  plans, usage) and a profile called Work, and ignores this Mac's settings, so nothing real is
  published; `--lang en` keeps the picture English on a Mac in another language. It never uses
  logos: both companies ask that their logos be used only with permission. If a change adds
  something personal to the panel (a name, an organisation, a path), extend `--sample` to replace
  it too.
- **demo.png:** regenerate it with `just demo` whenever `screenshot.png` would change, then look
  at the result. It is an animated PNG of two sample panels.
- **menubar.png:** regenerate it with `just menubar` whenever the menu bar item's look changes,
  then look at the result. The recipe renders with `--sample --lang en`: made-up profiles, in
  English, and app names, never logos.
- **social.png:** regenerate it with `just social` whenever `screenshot.png` or the app icon
  changes, or what its text says is no longer true, then look at the result. GitHub does not read
  it from the repository and has no API for setting it, so when it changes, tell the user to
  upload it again: the repository's Settings, General, Social preview. It keeps the "Not
  affiliated with Anthropic or OpenAI" line and has no logos of theirs.

Wherever the app is described to the public (this picture, the GitHub description and topics,
the README, posts), do not present it as a way to get around usage limits or anything else that
might be against Anthropic's or OpenAI's terms of use: profiles keep work and personal apart.

## Pull requests

A pull request that changes how the app looks (the panel, its forms, the menu bar item) shows the
result in its description, as a picture; put the look before next to it when that helps to
compare. Do not open one without it.

- For the panel, `screenshot.png` as regenerated in the same change is that picture. Link it by
  commit, so that it keeps showing what the pull request did:
  `https://raw.githubusercontent.com/maciaszczykm/twinkle/<commit>/assets/screenshot.png`. The same
  address with the commit the branch started from is the look before (for commits from before the
  pictures moved into `assets/`, without that folder).
- For the menu bar item, `menubar.png` is that picture, linked by commit in the same way.
- For what the two pictures do not show (a form, the settings, a row under the pointer, the menu
  bar item's animation), render it with `just snapshot` or `just snapshot-label`, always with
  `--sample` so that no real account is published. Such a picture has to be uploaded to GitHub by hand; if you
  cannot, say which pictures are missing and where they are.

## Languages

The interface is in English and Polish, following the Mac unless one is picked in the settings;
the command line is English only. Polish text lives in `polishText` in
`Sources/Twinkle/Language.swift`, keyed by the English text and looked up with `tr(...)`;
sentences with a name in them are written out in both languages where they are built. Any new or
changed interface text needs its Polish counterpart in the same change. Check both with
`just snapshot <file.png> --lang pl` and `--lang en`.

## Rules

- Account details come from local files only. Do not read sign-in tokens or call Anthropic's or
  OpenAI's services for usage or identity. The one token read is Codex's `id_token`, decoded on
  this Mac for the email and plan written in it. Codex limits are asked from the user's own
  `codex`, which does the contacting.
- The menu bar item always uses app names, never logos. Logos appear in the panel only behind the
  "Show app logos" setting, which is off by default.

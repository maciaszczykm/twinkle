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
  - `PanelModel.swift`: rows, favourites, settings, and the things being created or deleted.
  - `Palette.swift`, `RowView.swift`, `PanelForms.swift`, `PanelView.swift`: the panel's views.
  - `MenuBarIcon.swift`: the menu bar item's image and its animation frames.
  - `Switcher.swift`: the app delegate: menu bar item, panel window, keys, actions.
  - `CommandLine.swift`: the `twinkle <profile> ...` commands and zsh completion.
  - `Snapshots.swift`: `--list`, `--snapshot` and `--snapshot-label`.
- `icon.swift`: draws `AppIcon.icns` (`swift icon.swift`).
- `Tests/TwinkleTests/`: the tests; `test.sh` runs them.
- `Formula/twinkle.rb`: the Homebrew formula; see Releasing.
- `build.sh`: runs `swift build`, wraps the binary into `~/Applications/Twinkle.app`, signs it ad
  hoc and links the `twinkle` command. Command Line Tools are enough; there is no Xcode project,
  though Xcode can open the folder as a package.
- `screenshot.png`: the panel picture shown in `README.md`.

## Build and check

```bash
./build.sh
```

After a build, restart the running app so it picks up the change:

```bash
pkill -f "Twinkle.app/Contents/MacOS"; open ~/Applications/Twinkle.app
```

Run the tests after any change to what they cover, and add one for new logic that reads files,
checks names or picks wording:

```bash
./test.sh
```

They live in `Tests/TwinkleTests/` and use Swift Testing. They cover the parts with no screen:
profile names and folders, reading accounts and usage from files, favourites order, the new
profile form's typing rules, and the Polish text. Tests that depend on the interface's language
belong in `LanguageTests`, which runs one test at a time because the language is one value for
the whole process. Nothing in the tests reads the real profile folders.

The panel and menu bar have no tests. Check their look from renders:

- `twinkle --snapshot <file.png> [--demo] [--logos] [--sample] [--draft [name]] [--settings] [--delete] [--hover <n>]`
  renders the panel; `--draft` shows the new profile form, with that name typed, `--settings` the
  settings, `--delete` the delete confirmation, and `--hover` the nth row's buttons.
- `twinkle --snapshot-label <file.png>` renders the menu bar item and its animation frames.
- `twinkle --list` prints the accounts as read.

## Releasing

Twinkle is installed with Homebrew from this repository, which doubles as its tap:
`Formula/twinkle.rb` builds a tagged version from source by running `./build.sh <prefix>`. To
release a version:

1. Set it in `Info.plist` (`CFBundleShortVersionString`) and commit.
2. Tag that commit `v<version>` and push the tag.
3. Point `Formula/twinkle.rb` at the new tag and its commit (`git rev-parse v<version>^{}`),
   commit and push.

The formula must keep working with the Command Line Tools alone, and `build.sh` must keep
building into the folder it is given without touching anything outside it.

## Keep the README and screenshot current

Do both as part of any change, not as a follow-up:

- **README.md:** update it whenever a change affects what it describes: features, requirements,
  install steps, command line forms, data sources, profile folders, settings, or the names and
  logos notice.
- **screenshot.png:** regenerate it whenever the panel's look or content changes (layout, colours,
  text, icons, rows, header, footer), then look at the result before finishing:

  ```bash
  ./build.sh && twinkle --snapshot "$PWD/screenshot.png" --sample --lang en
  ```

  Always use `--sample` and `--lang en`: without `--lang` the picture comes out in the Mac's
  language. It swaps in made-up accounts (emails, plans, usage) and a profile called Work, so no real account
  details are published. Never pass `--logos` for this picture: both companies ask that their logos
  be used only with permission. If a change adds something personal to the panel (a name, an
  organisation, a path), extend `--sample` to replace it too.

## Languages

The interface is in English and Polish, following the Mac unless one is picked in the settings;
the command line is English only. Polish text lives in
`polishText` in `Sources/Twinkle/Language.swift`, keyed by the English text and looked up with `tr(...)`; sentences
with a name in them are written out in both languages where they are built. Any new or changed
interface text needs its Polish counterpart in the same change. Check both with
`--snapshot ... --lang pl` and `--lang en`.

## Rules

- Account details come from local files only. Do not read sign-in tokens or call Anthropic's or
  OpenAI's services for usage or identity.
- The menu bar item always uses app names, never logos. Logos appear in the panel only behind the
  "Show app logos" setting, which is off by default.

# Twinkle

[![CI](https://github.com/maciaszczykm/twinkle/actions/workflows/ci.yml/badge.svg)](https://github.com/maciaszczykm/twinkle/actions/workflows/ci.yml)

Twinkle is a macOS menu bar app for switching between Claude and Codex profiles.
Keep work and personal sign-ins, history and settings separate, and check usage
without leaving your current window. You can also open Gemini for Mac and see when it’s running.

<p align="center">
  <img src="assets/menubar.png" width="222" alt="Twinkle's waveform and Default and Work profile labels on light and dark menu bars">
</p>

## Install

On macOS 14 or later, with [Homebrew](https://brew.sh):

```bash
brew install --cask maciaszczykm/tap/twinkle
```

This puts Twinkle in your Applications folder, built for Apple silicon and Intel, and adds the
`twinkle` command. Open it like any other app; to have it start with your Mac, turn on **Open at
login** in its settings (the gear button). `brew upgrade` brings new versions.

Twinkle is not notarized by Apple, which a downloaded app normally has to be before macOS opens
it. The cask takes the download's quarantine mark off so that it opens. If you would rather not
rely on that, [build it yourself](#build-from-source).

## Twinkle in action

Click a profile to preview its usage. The green button shows whether the app is running.
Click it to bring the profile to the front or launch it.

<p align="center">
  <img src="assets/demo.png" width="472" alt="With Claude Work in front, the pointer selects Codex Default, previews its usage, then clicks Open. Codex Default is now marked Frontmost.">
</p>

<p align="center">
  <a href="assets/screenshot.png">View a still screenshot</a>
</p>

## Features

- Press ↑ or ↓ to preview a profile and Return to open it. Click the arrow beside
  any profile to open it directly. A short wave marks the front window. A solid
  dot means running in the background and an empty circle means closed.
- Choose **System**, **Light** or **Dark** under **Settings → Theme**. The panel follows
  your Mac by default. The light theme pairs a dark green preview with a pale green panel.
  The power button in the header or ⌘Q quits Twinkle.
- When you open the panel or change profiles, the preview and selected row briefly light up
  as sparks rise above the meters. The preview border shifts gently over a ten-second loop.
  Reduce Motion and Increase Contrast disable these effects.
- Each meter shows usage, with a tick for elapsed
  time when the reset is known. At 90% the reading changes colour. Click a profile or
  its percentages to preview all limits on the card. Hover over a meter for elapsed
  time and remaining usage. Missing readings leave their cells blank in the profile list.
- The profile list shows the account plan next to the email address when available.
  Default profiles stay first. Use **…** or right-click to pin a profile within its group,
  quit a running instance or delete a closed profile. The default profile cannot be deleted.
  In the **…** menu and Settings menus, use ↑ and ↓ to select, Return to confirm and Escape to dismiss.
  With more than six profiles, use the search field above the preview to filter by name, app or email.
- Twinkle can show the active profile name in the menu bar, skip default profiles,
  or show only the waveform. Choose **Profile in menu bar** in Settings (⌘,).
- Enable ⌃⌥T in Settings to open the panel from anywhere. Create profiles with **+** or ⌘N.
- Runs terminal commands as a profile: `twinkle work claude`.
- Speaks English and Polish. It follows your Mac's language unless you pick one in its settings
  (the gear button), which also show its version. Times follow your Mac's 12- or 24-hour clock.

Gemini for Mac has one **Default** entry. Use it to open, focus, pin or quit the app.
The preview shows the app’s status and an Open button. Switch accounts in Gemini itself.
Twinkle doesn’t read your Google account, plan or usage.

Each Claude or Codex profile is its own copy of the app's folders, so sign-ins, history and settings stay
apart. The default profile is the app as installed.

`twinkle work claude` runs Claude Code as the Work profile. If an app has no profile of that
name, its own command is refused instead of running as the default account. Only the command you
type is looked at: a shell or script that starts `claude` is not checked, and variables you have
already set, such as an API key, still apply.

## Requirements

- macOS 14 or later
- At least one of Claude, Codex, their command line tools or [Gemini for Mac](https://support.google.com/gemini/answer/17011627).
  Gemini requires Apple silicon and macOS 15 or later. Twinkle hides apps that aren’t installed.

## Build from source

With the Xcode Command Line Tools, build the app into a folder of your choice:

```bash
./build.sh ~/Applications
```

This builds the Swift package and wraps it into `Twinkle.app` there. For the `twinkle` command,
link the app's binary into a folder on your `PATH`:

```bash
ln -s ~/Applications/Twinkle.app/Contents/MacOS/Twinkle /usr/local/bin/twinkle
```

## Working on it

The chores are recipes in the `justfile`; [just](https://just.systems) runs them, and `just` on
its own lists them. They use a copy of the app built into `.build/app`, apart from an installed
one.

| | |
|---|---|
| `just run` | Build, and open this copy in place of the running Twinkle |
| `just stop` | Quit it and go back to the installed copy |
| `just test` | Run the tests |
| `just format` | Put the Swift code in the project's style; `just lint` only checks it |
| `just security` | Check for security mistakes; see [SECURITY.md](SECURITY.md) |
| `just snapshot <file.png> [options]` | Render the panel to a picture, to check its look |
| `just screenshot` | Redo `assets/screenshot.png`, the panel's picture, with made-up accounts |
| `just demo` | Rebuild the [profile switching demo](#twinkle-in-action) with fictional accounts |
| `just snapshot-label <file.png> [--sample]` | Render the menu bar item to a picture, to check its look |
| `just menubar` | Redo the menu bar picture above, with made-up profiles |
| `just social` | Redo `assets/social.png`, the picture GitHub shows for a shared link |
| `just notes [version]` | Print a version's release notes from `CHANGELOG.md`; `just check-notes` checks every version has some |
| `just release <version>` | Tag a version; GitHub then builds the download and updates the cask |

`swift scripts/icon.swift` redraws the app icon.

For a reproducible panel with fictional accounts, use `just snapshot /tmp/panel.png --sample --lang pl`.
Add `--light` for light mode, `--front 0` for no front window, `--select 4` to preview a
different profile, or `--settings`, `--draft studio` or `--delete` for a subview.
Use `--partial` to preview profiles with one or both usage readings missing.
Use `--hover-switch` for the status button’s action label. Use `--hover 4 --dropdown more` for the fourth profile’s menu or `--single --dropdown more` for the single profile’s menu.
Use `--settings --dropdown theme` to show the theme choices.
Sample snapshots skip account discovery and Codex checks. Add `--logos --select 3` to check the installed Gemini icon locally. Use `--sample` without `--logos`
for any public image.

## Command line

```
twinkle <profile> <command> [<argument>...]   run a command as a profile
twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
twinkle default -a gemini                     open or focus Gemini for Mac
twinkle profiles                              list the profiles
twinkle shell-init                            print zsh completion
twinkle --help | -h | --version               print these forms, or the version
```

Twinkle doesn’t manage Gemini CLI profiles. It refuses a direct command such as
`twinkle work gemini` to avoid silently using the CLI’s current account.

For completion, add this to `.zshrc` after `compinit`:

```zsh
(( $+commands[twinkle] )) && eval "$(twinkle shell-init)"
```

## Where the data comes from

Twinkle reads account details from files the apps keep on your Mac. It makes no network requests
of its own, and the only thing it takes from a sign-in file is the email and plan written in it.
For Codex limits it starts your own `codex`, which contacts OpenAI with that profile's sign-in,
unless **Get limits via Codex** is turned off in its settings.

- **Gemini:** macOS reports whether the desktop app is installed, running or in front.
  Twinkle doesn’t inspect Gemini’s folders or process arguments.
- **Claude:** email and plan from Claude's account file, usage from two readings: the desktop
  app's last saved one, which only changes while the app is running, and the one Claude Code
  keeps in the account file, which only changes when Claude Code checks its usage. Each limit
  shows the newer of the two. Reset times and a model's own limit come from Claude Code's
  alone, so without it a percentage stands by itself. A reading from before a known reset is
  left out.
- **Codex:** email and plan from Codex's sign-in file, limits by asking your own installed
  `codex` for them, when the panel opens and the previous check is over a minute old. With **Get limits via Codex**
  turned off, the limits are the last ones Codex wrote down in its session logs, so they only
  change while Codex is used. A missing reset time leaves the reported percentage visible.

## Profiles on disk

| | Config | App data |
|---|---|---|
| Claude | `~/.claude-<name>` | `~/Library/Application Support/Claude-<Name>` |
| Codex | `~/.codex-<name>` | `~/Library/Application Support/Codex-<Name>` |

A name is lowercase letters, numbers and hyphens, up to 32 characters; it starts with a letter
and does not end with a hyphen. Deleting a profile moves its folders to the Trash.

## Names and logos

Twinkle is an independent project. It is not made by, affiliated with, sponsored by or endorsed
by Anthropic, OpenAI or Google. Gemini is a trademark of Google LLC. Claude is a trademark of Anthropic, PBC. Codex, ChatGPT and OpenAI are
trademarks of OpenAI. Their names are used here only to say which apps Twinkle works with.

The panel shows app names by default. Turn on **Settings → Show app logos** to see icons
in the profile list and on the selected card. Twinkle asks macOS for the icons of installed
Claude, Codex and Gemini apps. It falls back to the app name when an icon is unavailable.
Twinkle bundles none of these icons. The menu bar always uses profile names.

Leave **Show app logos** off for public screenshots unless you have permission to publish
the icons. See each company’s guidelines for details.

- [Anthropic Trademark Guidelines](https://www.anthropic.com/legal/trademark-guidelines)
- [OpenAI brand guidelines](https://openai.com/brand/)
- [Google brand guidance](https://about.google/brand-resource-center/guidance/)

## License

[MIT](LICENSE). Twinkle comes with no warranty; you use it at your own risk. The license covers Twinkle itself, not the names or logos of Claude, Codex or Gemini.

# Twinkle

[![CI](https://github.com/maciaszczykm/twinkle/actions/workflows/ci.yml/badge.svg)](https://github.com/maciaszczykm/twinkle/actions/workflows/ci.yml)

Keep work and personal apart in the Claude and Codex desktop apps. Twinkle is a macOS menu bar
app that gives each its own profile, with its own sign-in, history and settings. Switch between
them in a click and see each one's usage.

<p align="center">
  <img src="assets/menubar.png" width="210" alt="Twinkle's menu bar item on a light and a dark menu bar: the sparkles alone, then with Claude over Default and with Codex over Work next to them">
</p>

<p align="center">
  <img src="assets/demo.png" width="372" alt="The Twinkle panel, alternating between a Claude profile and a Codex profile in front, each as a card with its usage against time, with the other profiles listed under it">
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

## Features

- Lists every profile of both apps, with the account's email, plan and usage limits.
- Shows which profiles are running. Clicking one brings it to the front, or starts it. A running
  profile's row turns from green to amber to red as its usage fills up. A limit on one model
  alone does not count towards that colour.
- Puts the account of the Claude or Codex window in front on a card above the others, with each
  limit written out. Where the reset time is known, a tick on the bar marks how much of the
  window has passed, and a line says whether usage is under or ahead of that pace. A model with
  a weekly limit of its own gets a bar there too.
- Names the profile of the Claude or Codex window in front, right in the menu bar: the app's
  name over the profile's, next to Twinkle's sparkles. The settings can leave the default
  profile unnamed, or every profile.
- Opens from any app with ⌃⌥T, once that is turned on in its settings.
- Creates profiles right in the panel (the plus button or ⌘N). Point at an account for its
  buttons: favourite, quit while it is running, delete while it is not. The default profile
  cannot be deleted.
- Keeps your favourite accounts at the top of the list.
- Runs terminal commands as a profile: `twinkle work claude`.
- Speaks English and Polish. It follows your Mac's language unless you pick one in its settings
  (the gear button), which also show its version. Times follow your Mac's 12- or 24-hour clock.

Each profile is its own copy of the app's folders, so sign-ins, history and settings stay
apart. The default profile is the app as installed.

`twinkle work claude` runs Claude Code as the Work profile. If an app has no profile of that
name, its own command is refused instead of running as the default account. Only the command you
type is looked at: a shell or script that starts `claude` is not checked, and variables you have
already set, such as an API key, still apply.

## Requirements

- macOS 14 or later
- The Claude desktop app, the Codex desktop app, or their command line tools. An app that is
  not installed is left out.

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
| `just demo` | Redo the animation above, with made-up accounts |
| `just snapshot-label <file.png> [--sample]` | Render the menu bar item to a picture, to check its look |
| `just menubar` | Redo the menu bar picture above, with made-up profiles |
| `just social` | Redo `assets/social.png`, the picture GitHub shows for a shared link |
| `just notes [version]` | Print a version's release notes from `CHANGELOG.md`; `just check-notes` checks every version has some |
| `just release <version>` | Tag a version; GitHub then builds the download and updates the cask |

`swift scripts/icon.swift` redraws the app icon.

## Command line

```
twinkle <profile> <command> [<argument>...]   run a command as a profile
twinkle <profile> -a claude|codex             bring the profile's desktop app to the front, or start it
twinkle profiles                              list the profiles
twinkle shell-init                            print zsh completion
twinkle --help | -h | --version               print these forms, or the version
```

For completion, add this to `.zshrc` after `compinit`:

```zsh
(( $+commands[twinkle] )) && eval "$(twinkle shell-init)"
```

## Where the data comes from

Twinkle reads account details from files the apps keep on your Mac. It makes no network requests
of its own, and the only thing it takes from a sign-in file is the email and plan written in it.
For Codex limits it starts your own `codex`, which contacts OpenAI with that profile's sign-in,
unless **Ask Codex for limits** is turned off in its settings.

- **Claude:** email and plan from Claude's account file, usage from two readings: the desktop
  app's last saved one, which only changes while the app is running, and the one Claude Code
  keeps in the account file, which only changes when Claude Code checks its usage. Each limit
  shows the newer of the two. Reset times and a model's own limit come from Claude Code's
  alone, so without it a percentage stands by itself. A reading from before a known reset is
  left out.
- **Codex:** email and plan from Codex's sign-in file, limits by asking your own installed
  `codex` for them, when Twinkle starts and when the panel opens. With **Ask Codex for limits**
  turned off, the limits are the last ones Codex wrote down in its session logs, so they only
  change while Codex is used.

## Profiles on disk

| | Config | App data |
|---|---|---|
| Claude | `~/.claude-<name>` | `~/Library/Application Support/Claude-<Name>` |
| Codex | `~/.codex-<name>` | `~/Library/Application Support/Codex-<Name>` |

A name is lowercase letters, numbers and hyphens, up to 32 characters; it starts with a letter
and does not end with a hyphen. Deleting a profile moves its folders to the Trash.

## Names and logos

Twinkle is an independent project. It is not made by, affiliated with, sponsored by or endorsed
by Anthropic or OpenAI. Claude is a trademark of Anthropic, PBC. Codex, ChatGPT and OpenAI are
trademarks of OpenAI. Their names are used here only to say which apps Twinkle works with.

Twinkle contains none of their artwork. It refers to the apps by name: always in the menu bar,
and by default in its panel. The **Show app logos** setting (gear button in the panel) instead shows
the icons of the apps installed on your Mac in the panel, read from those apps at run time. Both companies ask that their logos be used only with their
permission, so if you publish screenshots or anything else made with Twinkle, leave that
setting off or get their permission first:

- [Anthropic Trademark Guidelines](https://www.anthropic.com/legal/trademark-guidelines)
- [OpenAI brand guidelines](https://openai.com/brand/)

## License

[MIT](LICENSE). Twinkle comes with no warranty; you use it at your own risk. The license covers Twinkle itself, not the names or logos of Claude and Codex.

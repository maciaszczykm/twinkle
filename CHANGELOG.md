# Changelog

What changed in each version of Twinkle, newest first. Changes that are merged but not yet
released are listed under Unreleased.

## Unreleased

## 1.8.0 — 2026-12-17

- Remove Gemini for Mac from the panel, menu bar and command line. Gemini manages its own accounts.

## 1.7.0 — 2026-12-15

- Leave missing usage percentages blank for Claude and Codex. A measured zero still appears as 0%.
- Open, focus, pin or quit Gemini for Mac from its Default entry. The preview shows whether Gemini is running or in front. Twinkle doesn’t read your Google account or usage.
- Turn on **Show app logos** to see the installed Gemini icon in the profile list and preview.

## 1.6.0 — 2026-12-15

- Show Control, Option and T as individual keycaps in Settings.
- Preview a profile’s usage in the new Studio panel. Click a row or use the arrow keys to select it, then press Return or click the green status button to open it.
- See plans beside email addresses, with default profiles first. Pin profiles within their group and search by name, app or email above the preview when there are more than six profiles.
- Compare usage with elapsed time on segmented meters. The preview stays in place across profiles, even when readings are missing or stale.
- Choose System, Light or Dark in Settings. The preview border and meter highlights animate while visible and respect Reduce Motion and Increase Contrast. Optional app logos appear in the list and preview.
- Open keyboard-accessible menus for profile actions and settings. Usage updates keep menus open. Quitting a profile clears its frontmost indicator and closes its action menu.
- Create profiles and adjust settings inside the panel. Keep the form on screen during resizing and quit Twinkle directly from the header.
- Show a waveform and the active profile name in the menu bar. A matching wave marks the frontmost profile in the list.
- Start live Codex checks when the panel opens. Keep reported usage if the reset time is missing and clear expired readings after a known reset. Handle invalid readings safely.
- Replace local builds without overwriting signed code in a running process.

## 1.5.0 — 2026-12-07

- ⌃⌥T can open the panel from any app. Turn it on in the settings; it is off unless you do.
- The settings choose which profiles the menu bar names: every one, all but the default, or
  none.
- The language is picked from a menu in the settings, as Auto, English or Polski, in place of
  Auto, EN and PL side by side.
- The settings are one line each, led by an icon. What a setting does in more words shows when
  the pointer rests on it.
- **Ask Codex for limits** in the settings stops Twinkle from starting your `codex`, which
  contacts OpenAI. Codex limits then come from what Codex logged in its sessions.
- Times follow the Mac's 12- or 24-hour clock. They were always on the 24-hour one.

## 1.4.0 — 2026-12-04

- A usage or window length out of any sensible range in the apps' files no longer crashes Twinkle.
- New profiles' folders are readable by your user alone. Folders made before keep their permissions.
- The app is built with the hardened runtime, so other programs cannot load code into it.
- The app carries its license.
- The settings show Twinkle's version, and that it is not affiliated with Anthropic or OpenAI.
- Codex is told Twinkle's real version when asked for limits.

## 1.3.0 — 2026-12-04

- Claude accounts show when their 5-hour and weekly limits reset, with the pace tick and line on
  the card, and a model's own weekly limit as a further bar there. These come from the reading
  Claude Code keeps, so they show for profiles that use it.
- Fixed: a Claude percentage from before the limit last reset could be shown as current, where
  Claude Code's reading knows of the reset.

## 1.2.0 — 2026-12-04

- The menu bar item is narrower: the app's name stands small above the profile's name, in place
  of the two side by side with the profile in a box.
- Fixed: after the language was changed in the settings, the accounts stayed in the old one until the
  panel was closed and opened again.
- The language is picked in the settings as Auto, EN or PL.
- The panel has a new layout. The account whose window is in front stands on a card above the
  others, outlined and tinted in the colour of its usage, with each limit written out. Where the reset
  time is known, a tick on the bar marks how much of the window has passed and a line says
  whether usage is under or ahead of that pace.
- The panel has more depth and some motion. The card's and a running row's tints fade across
  them, usage bars lighten along their length, a running account's dot gives off a soft light
  that breathes, and a bar past 80% glows red. When the panel opens it settles into place, its
  bars fill one after another and the pace ticks land last; a row leans a little under the
  pointer. With Reduce Motion on, nothing moves.
- Rows lead with the profile's name and show the plan in a chip, with the email underneath.
  Usage stands in two labelled columns, 5h and Week; a column no listed account has a limit for
  is left out.
- The panel's header and the key hints in its footer are gone; the footer carries the Twinkle
  name, whose sparkles twinkle under the pointer. The keys work as before.
- Fixed: Twinkle could quit without a word when the installed `codex` exited as soon as it was
  asked for its limits.
- `twinkle --help` and `twinkle --version` print the command's forms and its version. They used
  to start a second copy of the menu bar app, as did `twinkle` alone in a terminal.
- `twinkle work codex` is refused when Codex has no Work profile. It used to run as the default
  account.
- A profile's name can no longer end with a hyphen, and a reserved name is called reserved, not
  taken.
- The open panel notices apps starting and quitting. A row could stay marked as running after a
  slow quit.
- An app that cannot be opened now says why.
- A Claude plan with a limit multiplier but no plan type no longer starts with a space.
- A `codex` installed while Twinkle is running is found without a restart.
- Codex limits are asked for every profile at once, when Twinkle starts and when the panel
  opens, no longer every 10 minutes in the background. The panel opens a little faster.

## 1.1.1 — 2026-12-04

- Twinkle's cask moved to its own tap, so installing is one command:
  `brew install --cask maciaszczykm/tap/twinkle`. If you installed it from the earlier tap, run
  `brew uninstall --cask twinkle` and `brew untap maciaszczykm/twinkle` first.
- The Homebrew formula is gone; the cask replaces it. If you installed 1.0.0 with
  `brew install`, run `brew uninstall --formula twinkle` first.

## 1.1.0 — 2026-12-04

- Twinkle now installs as a Homebrew cask, into the Applications folder, where it shows up like
  any other app. The download is built for Apple silicon and Intel. **Open at login** in its
  settings works for this copy; `brew services` is no longer needed.
- The app's identifier is now `io.github.maciaszczykm.twinkle`. Favourites, the language and the
  other settings are carried over on the first start.
- Pictures made with `--sample` no longer follow the Mac's own settings, such as app logos.
- Under the hood: the code is a Swift package split by concern, with tests, a formatter and CI.

## 1.0.0 — 2026-12-04

First release.

- Lists every profile of the Claude and Codex desktop apps with its email, plan and usage, read
  from local files, and opens or brings forward the one you pick.
- Names the profile in front in the menu bar.
- Creates and deletes profiles in its panel, keeps favourites first, and tints a running
  profile's row by its usage.
- English and Polish.
- The `twinkle` command runs commands as a profile.

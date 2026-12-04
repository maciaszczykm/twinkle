# Changelog

What changed in each version of Twinkle, newest first. Changes that are merged but not yet
released are listed under Unreleased.

## Unreleased

- The Homebrew formula is gone; the cask replaces it. If you installed 1.0.0 with
  `brew install`, run `brew uninstall --formula twinkle`, then install the cask.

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

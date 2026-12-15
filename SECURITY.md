# Security

## Reporting a problem

Report it privately, through **Report a vulnerability** on the repository's
[Security tab](https://github.com/maciaszczykm/twinkle/security), not in a public issue. Only
the latest release is fixed.

## What is at stake

Twinkle holds no secrets of its own. What it touches is the apps' profile folders, which hold
sign-ins and history, and the keeping apart of one account from another. It makes no network
requests of its own (the `codex` it starts for limits does, unless that is turned off in its
settings), has no third-party packages, and asks for no special permissions from macOS: its
keyboard shortcut is a hot key, which needs none. From a sign-in it takes only the email and plan.

For Gemini, Twinkle only uses macOS to find and control the installed desktop app and obtain its icon when requested.
It reads no Google account data.

## Attack vectors

| Way in | What could happen | What stands against it |
|---|---|---|
| The release download | A changed build reaches everyone who upgrades. The app is signed ad hoc, is not notarized, and the cask removes its quarantine mark, so macOS checks nothing. | The cask pins the zip's SHA-256. Both the zip and the pin rest on this GitHub account and the release workflow. |
| The release workflow | A taken-over action, or a stolen `TAP_TOKEN`, publishes a release or changes the cask. | Actions are pinned to a commit, and only the last step is given the token, which is meant to write to the tap only. `main` takes changes through pull requests, though admins can bypass that. |
| A pull request | Code that runs in CI or ends up in a release. | CI runs on `pull_request` with read access and no secrets. |
| Account and usage files | Contents Twinkle did not expect: wrong values, or a crash. | Files are read as JSON, nothing in them is run, and their numbers are kept within bounds. |
| The `codex` it runs | Twinkle starts the first `codex` on `PATH` or in the usual install folders, by itself, to ask for limits. Whatever can write there runs as you. | Nothing beyond the folders' own permissions. Turning off **Ask Codex for limits** in the settings stops Twinkle from starting it. |
| `twinkle <profile> <command>` | A command uses another account than the one meant: through a wrapper such as a shell or script, or because a variable such as an API key is already set. | An app's own command is refused when the profile does not exist for it. This is a convenience, not a boundary. |
| Profile names | A name that reaches outside the profile folders. | Names are limited to lowercase letters, numbers and hyphens, both when typed and when read from disk. The default profile cannot be deleted, and deleting moves to the Trash. New profile folders are readable by their owner alone. |
| Other software running as you | It can read the profiles. | The hardened runtime keeps it from loading code into Twinkle. Reading is out of scope: Twinkle's profiles separate accounts, not programs. |

## Checks

`just security` runs [`scripts/security.sh`](scripts/security.sh): that the code has no
networking, use of access or refresh tokens, or packages, and that no secret of a known shape was committed. With
gitleaks, actionlint and zizmor installed it runs those too. The Security workflow runs all of
them on pull requests, on `main` and every week.

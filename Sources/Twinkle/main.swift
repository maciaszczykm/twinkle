// Menu bar switcher for profiles of the Claude and Codex desktop apps: one account per profile.
// Gemini for Mac opens as installed and manages its own accounts.
// Previewing a profile leaves its window alone. Open activates or starts it. Profiles can be
// created and deleted from its panel, and `twinkle <profile> <command>` runs a command as one.
// A profile is nothing but folders, so the ones on disk are the list:
//   ~/.claude-<name>  ~/Library/Application Support/Claude-<Name>
//   ~/.codex-<name>   ~/Library/Application Support/Codex-<Name>
// Account details come from local files; live Codex limits are asked from the user's own Codex.

import AppKit

if CommandLine.arguments.dropFirst().first != "--snapshot"
  && CommandLine.arguments.dropFirst().first != "--snapshot-label"
{
  carryOverSettings()
}

// The same binary is the `twinkle` command and has a few checks for the terminal. Each of these
// leaves if the arguments were for it, and returns if not.
runCommandLine()
runDebugCommands()

let delegate = Switcher()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()

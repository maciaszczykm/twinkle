// The panel's keys.

import AppKit

extension Switcher {
  /// The panel's keys: arrows to move, return to open, ⌘N for a new
  /// profile, escape to close. Returns whether the key was used.
  func handleKey(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    if removal != nil {
      // Only escape, to cancel: deleting takes a click, so that no stray key does it.
      if event.keyCode == 53 { cancelRemoval() }
      if command, event.charactersIgnoringModifiers == "q" { NSApp.terminate(nil) }
      return true
    }
    if draft != nil { return handleDraftKey(event) }
    let rows = self.rows
    switch event.keyCode {
    case 53:  // escape puts an open menu away first, then the settings, then the panel
      if dropdown != nil { openDropdown(nil) } else if settingsShown { showSettings() } else { hide() }
    case 125, 126:  // down, up
      guard !rows.isEmpty else { return true }
      let down = event.keyCode == 125
      if let current = rows.firstIndex(where: { $0.id == selected }) {
        selected = rows[(current + (down ? 1 : rows.count - 1)) % rows.count].id
      } else {
        selected = (down ? rows.first : rows.last)?.id
      }
      render()
    case 36, 76:  // return, enter
      if let row = rows.first(where: { $0.id == selected }) { open(row) }
    default:
      let key = event.charactersIgnoringModifiers ?? ""
      if command, key == "n" {
        toggleDraft()
      } else if command, key == "," {
        showSettings()
      } else if command, key == "q" {
        NSApp.terminate(nil)
      } else {
        return false
      }
    }
    return true
  }

  /// The keys while the new profile form is shown: typing goes to the name, return creates the
  /// profile, escape puts the form away. Every key is used, so none reaches the rows.
  func handleDraftKey(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    let key = event.charactersIgnoringModifiers ?? ""
    switch event.keyCode {
    case 53:  // escape
      toggleDraft()
    case 36, 76:  // return, enter
      createProfile()
    case 51, 117:  // delete, forward delete
      if command { draft?.name = "" } else if draft?.name.isEmpty == false { draft?.name.removeLast() }
      draft?.failure = nil
      render()
    default:
      if command, key == "q" {
        NSApp.terminate(nil)
      } else if command, key == "n" {
        toggleDraft()
      } else if command, key == "v" {
        draft?.type(NSPasteboard.general.string(forType: .string) ?? "")
        render()
      } else if !command, !event.modifierFlags.contains(.control) {
        draft?.type(event.characters ?? "")
        render()
      }
    }
    return true
  }
}

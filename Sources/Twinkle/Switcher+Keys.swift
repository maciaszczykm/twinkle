// Route navigation to the visible page only. The field editor retains native editing keys.
import AppKit

extension Switcher {
  func handleKey(_ event: NSEvent) -> Bool {
    let command = event.modifierFlags.contains(.command)
    let key = event.charactersIgnoringModifiers ?? ""
    let editing = window?.firstResponder is NSTextView
    if command && key == "q" { NSApp.terminate(nil); return true }
    if let target = menuTarget {
      let items = makePanelView().commands
      guard !items.isEmpty else { showMenu(nil); return true }
      switch event.keyCode {
      case 53: showMenu(nil)
      case 125, 126, 48:
        let up = event.keyCode == 126 || (event.keyCode == 48 && event.modifierFlags.contains(.shift))
        let index = (menuIndex ?? (up ? 0 : -1)) + (up ? -1 : 1)
        showMenu(target, index: (index + items.count) % items.count)
      case 36, 76, 49:
        if let index = menuIndex, items.indices.contains(index) {
          showMenu(nil)
          items[index].run()
        }
      default: break
      }
      return true
    }
    if event.keyCode == 53 {
      if settingsShown || removal != nil || draft != nil || launchFailure != nil {
        back()
      } else if !query.isEmpty {
        filter("")
      } else {
        hide()
      }
      return true
    }
    if removal != nil { return event.keyCode == 36 || event.keyCode == 76 }
    if editing && command {
      let selectors: [String: Selector] = [
        "a": #selector(NSText.selectAll(_:)), "v": #selector(NSText.paste(_:)),
        "x": #selector(NSText.cut(_:)), "c": #selector(NSText.copy(_:)),
      ]
      if let selector = selectors[key] { return NSApp.sendAction(selector, to: nil, from: nil) }
    }
    if command && key == "n" && sections.canCreateProfiles { toggleDraft(); return true }
    if command && key == "," { showSettings(); return true }
    if settingsShown { return false }
    if draft != nil {
      if editing && (event.keyCode == 36 || event.keyCode == 76) { createProfile(); return true }
      return false
    }
    if event.keyCode == 48 { return false }
    let list = rows
    guard !list.isEmpty else { return false }
    let current = list.firstIndex { $0.id == selected } ?? list.firstIndex { $0.id == frontRow } ?? 0
    switch event.keyCode {
    case 125, 126:
      guard launchFailure == nil else { return false }
      let step = event.keyCode == 125 ? 1 : list.count - 1
      selected = list[(current + step) % list.count].id
      render()
    case 36, 76:
      guard !editing || !query.isEmpty else { return false }
      if !editing && window?.firstResponder !== hosting && window?.firstResponder !== window { return false }
      open(list[current])
    default: return false
    }
    return true
  }
}

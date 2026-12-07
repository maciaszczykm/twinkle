// What opens in the panel above its footer: the new profile form, the delete confirmation, the settings.

import AppKit
import SwiftUI

/// The form for a new profile, shown in the panel above its footer: a name, typed straight
/// into the panel, and the apps to create it for.
struct DraftView: View {
  let draft: ProfileDraft
  let actions: PanelActions

  private var note: String {
    if let problem = draft.problem { return problem }
    return tr("Keeps its own sign-in and history. Sign in from a private browser window.")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(tr("New profile")).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.label)

      HStack(spacing: 0) {
        if draft.name.isEmpty {
          caret
          Text(tr("Name, such as client")).foregroundStyle(Palette.muted).padding(.leading, 1)
        } else {
          Text(draft.name).foregroundStyle(Palette.text).lineLimit(1)
          caret
        }
        Spacer(minLength: 0)
      }
      .font(.system(size: 13))
      .padding(.horizontal, 8).frame(height: 28)
      .background(Palette.lit, in: RoundedRectangle(cornerRadius: 7))
      .overlay {
        RoundedRectangle(cornerRadius: 7)
          .strokeBorder(draft.problem == nil ? Palette.green.opacity(0.7) : Palette.red.opacity(0.8), lineWidth: 1)
      }

      HStack(spacing: 6) {
        let available = apps.filter(isAvailable)
        if available.count > 1 {
          ForEach(available, id: \.name) { app in
            chip(app.name, on: draft.apps.contains(app.name)) { actions.toggleDraftApp(app) }
          }
        }
        Spacer(minLength: 0)
        Button(action: actions.createProfile) {
          Text(tr("Create")).font(.system(size: 12, weight: .medium))
            .foregroundStyle(draft.ready ? Palette.panel : Palette.muted)
            .padding(.horizontal, 12).frame(height: 24)
            .background(draft.ready ? Palette.green : Palette.lit, in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!draft.ready)
      }

      Text(note).font(.system(size: 11)).foregroundStyle(draft.problem == nil ? Palette.muted : Palette.red)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 4)
  }

  /// The insertion point, blinking.
  private var caret: some View {
    TimelineView(.periodic(from: Date(timeIntervalSinceReferenceDate: 0), by: 0.55)) { context in
      Rectangle().fill(Palette.green).frame(width: 1.5, height: 16)
        .opacity(Int(context.date.timeIntervalSinceReferenceDate / 0.55) % 2 == 0 ? 1 : 0)
    }
  }

  /// A toggle for one app: ticked and green while the profile will be created for it.
  private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 4) {
        Image(systemName: on ? "checkmark" : "plus").font(.system(size: 9, weight: .semibold))
        Text(title).font(.system(size: 12))
      }
      .foregroundStyle(on ? Palette.green : Palette.muted)
      .padding(.horizontal, 9).frame(height: 24)
      .background(on ? Palette.running : Color.clear, in: RoundedRectangle(cornerRadius: 7))
      .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(on ? Color.clear : Palette.border, lineWidth: 1) }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// Asks whether to delete a profile, in the panel above its footer.
struct RemovalView: View {
  let removal: Removal
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(removal.question).font(.system(size: 13, weight: .medium)).foregroundStyle(Palette.text)
        .fixedSize(horizontal: false, vertical: true)
      if let problem = removal.problem {
        Text(problem).font(.system(size: 11)).foregroundStyle(Palette.red).fixedSize(horizontal: false, vertical: true)
      } else {
        VStack(alignment: .leading, spacing: 3) {
          Text(tr("Its sign-in, history and settings will be moved to the Trash."))
            .font(.system(size: 11)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
          ForEach(removal.folders, id: \.self) { folder in
            Text(folder.replacingOccurrences(of: home, with: "~"))
              .font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Palette.label)
              .lineLimit(1).truncationMode(.middle)
          }
        }
      }
      HStack(spacing: 6) {
        Spacer(minLength: 0)
        button(tr("Cancel"), text: Palette.key, fill: Palette.lit, action: actions.cancelRemoval)
        button(
          tr("Move to Trash"), text: removal.running ? Palette.muted : Palette.panel,
          fill: removal.running ? Palette.lit : Palette.red, action: actions.confirmRemoval
        )
        .disabled(removal.running)
      }
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 4)
  }

  private func button(_ title: String, text: Color, fill: Color, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(text)
        .padding(.horizontal, 12).frame(height: 24)
        .background(fill, in: RoundedRectangle(cornerRadius: 7)).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// The settings, shown in the panel above its footer: one switch per setting.
struct SettingsView: View {
  let settings: PanelSettings
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Settings")).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.label)
        .padding(.bottom, 4)
      toggle(
        tr("Show app logos"), note: tr("In this panel, in place of the apps' names"), on: settings.logos,
        action: actions.toggleLogos)
      toggle(tr("Open at login"), note: nil, on: settings.login, action: actions.toggleLogin)
      toggle(
        polish ? "Otwieraj skrótem \(shortcutTitle)" : "Open with \(shortcutTitle)",
        note: tr("From any app, like a click on the icon"), on: settings.shortcut, action: actions.toggleShortcut)
      toggle(
        tr("Ask Codex for limits"), note: tr("Runs codex, which asks OpenAI"),
        on: settings.askCodex, action: actions.toggleAskCodex)
      dropdown(
        tr("Profile in menu bar"),
        [
          (tr("Always"), settings.menuBar == .always, { actions.setMenuBarProfile(.always) }),
          (tr("Not Default"), settings.menuBar == .notDefault, { actions.setMenuBarProfile(.notDefault) }),
          (tr("Never"), settings.menuBar == .never, { actions.setMenuBarProfile(.never) }),
        ])
      // Each language's code stays the same in both, so that either can be found from the other.
      picker(
        tr("Language"),
        [nil, "en", "pl"].map { language in
          (language?.uppercased() ?? tr("Auto"), settings.language == language, { actions.setLanguage(language) })
        })
      VStack(alignment: .leading, spacing: 1) {
        Text(["Twinkle", appVersion()].compactMap { $0 }.joined(separator: " "))
        Text(tr("Not affiliated with Anthropic or OpenAI"))
      }
      .font(.system(size: 11)).foregroundStyle(Palette.muted).padding(.top, 6)
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 2)
  }

  /// A setting's name and its choices next to it, the one picked lit.
  private func picker(_ title: String, _ choices: [(String, Bool, () -> Void)]) -> some View {
    HStack(spacing: 8) {
      Text(title).font(.system(size: 13)).foregroundStyle(Palette.text)
      Spacer(minLength: 0)
      HStack(spacing: 2) {
        ForEach(choices.indices, id: \.self) { index in
          let (label, on, action) = choices[index]
          Button(action: action) {
            Text(label).font(.system(size: 12, weight: on ? .medium : .regular))
              .foregroundStyle(on ? Palette.panel : Palette.key)
              .padding(.horizontal, 8).frame(height: 20)
              .background(on ? Palette.green : Color.clear, in: RoundedRectangle(cornerRadius: 6))
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(2).background(Palette.lit, in: RoundedRectangle(cornerRadius: 8))
    }
    .padding(.vertical, 5)
  }

  /// A setting's name and the choice picked, which opens a menu of the others: for choices too
  /// long to stand side by side. The menu is AppKit's, so that a snapshot can still draw the button.
  private func dropdown(_ title: String, _ choices: [(String, Bool, () -> Void)]) -> some View {
    HStack(spacing: 8) {
      Text(title).font(.system(size: 13)).foregroundStyle(Palette.text)
      Spacer(minLength: 0)
      Button(action: { popUpMenu(choices) }) {
        HStack(spacing: 5) {
          Text(choices.first(where: \.1)?.0 ?? "").font(.system(size: 12, weight: .medium))
            .foregroundStyle(Palette.text)
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Palette.key)
        }
        .padding(.horizontal, 10).frame(height: 24)
        .background(Palette.lit, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .padding(.vertical, 5)
  }

  /// A setting's name and a switch, green while it is on. The whole line is the button.
  private func toggle(_ title: String, note: String?, on: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        VStack(alignment: .leading, spacing: 1) {
          Text(title).font(.system(size: 13)).foregroundStyle(Palette.text)
          if let note { Text(note).font(.system(size: 11)).foregroundStyle(Palette.muted) }
        }
        Spacer(minLength: 0)
        Capsule().fill(on ? Palette.green : Palette.border).frame(width: 30, height: 18)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(on ? Palette.panel : Palette.key).frame(width: 14, height: 14).padding(2)
          }
      }
      .padding(.vertical, 5).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

/// Runs a menu item's action; kept by the item it belongs to.
private final class MenuChoice: NSObject {
  let action: () -> Void
  init(_ action: @escaping () -> Void) { self.action = action }
  @objc func choose() { action() }
}

/// Opens a menu of `choices` at the pointer, with a tick on the one picked.
private func popUpMenu(_ choices: [(String, Bool, () -> Void)]) {
  let menu = NSMenu()
  menu.autoenablesItems = false
  var picked: NSMenuItem?
  for (label, on, action) in choices {
    let choice = MenuChoice(action)
    let item = NSMenuItem(title: label, action: #selector(MenuChoice.choose), keyEquivalent: "")
    item.target = choice
    item.representedObject = choice  // the target is weak; this keeps it
    item.state = on ? .on : .off
    menu.addItem(item)
    if on { picked = item }
  }
  menu.popUp(positioning: picked, at: NSEvent.mouseLocation, in: nil)
}

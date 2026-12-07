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

/// The settings, shown in the panel above its footer: one line per setting, led by its icon. What
/// a setting does in more words shows when the pointer rests on it.
struct SettingsView: View {
  let settings: PanelSettings
  let actions: PanelActions

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(tr("Settings")).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.label)
        .padding(.bottom, 4)
      toggle(
        "photo", tr("Show app logos"), note: tr("In this panel, in place of the apps' names"), on: settings.logos,
        action: actions.toggleLogos)
      toggle("person.crop.circle", tr("Open at login"), on: settings.login, action: actions.toggleLogin)
      toggle(
        "keyboard", tr("Shortcut"), keys: shortcutKeys, note: tr("Opens this panel from any app"),
        on: settings.shortcut, action: actions.toggleShortcut)
      toggle(
        "gauge.with.dots.needle.50percent", tr("Ask Codex for limits"),
        note: tr("Runs codex, which asks OpenAI. Off: the limits Codex last logged"), on: settings.askCodex,
        action: actions.toggleAskCodex)
      dropdown(
        "menubar.rectangle", tr("Menu bar name"),
        note: tr("Which profiles the menu bar names while their window is in front"), id: "menubar")
      dropdown("globe", tr("Language"), id: "language")
      VStack(alignment: .leading, spacing: 1) {
        Text(["Twinkle", appVersion()].compactMap { $0 }.joined(separator: " "))
        Text(tr("Not affiliated with Anthropic or OpenAI"))
      }
      .font(.system(size: 11)).foregroundStyle(Palette.muted).padding(.top, 6)
    }
    .padding(.horizontal, 6).padding(.top, 10).padding(.bottom, 2)
    .overlayPreferenceValue(DropdownAnchor.self) { anchor in
      if let anchor, let open = settings.dropdown {
        GeometryReader { space in
          let button = space[anchor]
          let items = choices(open)
          let picked = CGFloat(items.firstIndex(where: \.on) ?? 0)
          ZStack(alignment: .topTrailing) {
            // A click anywhere else in the settings puts the menu away.
            Color.clear.contentShape(Rectangle()).onTapGesture { actions.openDropdown(nil) }
            // The menu lies over its button with the picked choice where the button's text is.
            DropdownMenu(choices: items, width: button.width) { actions.openDropdown(nil) }
              .offset(
                x: button.maxX - space.size.width,
                y: button.minY - DropdownMenu.inset - picked * DropdownMenu.itemHeight)
          }
        }
      }
    }
  }

  /// What a dropdown offers, by its id.
  private func choices(_ id: String) -> [DropdownChoice] {
    switch id {
    case "menubar":
      [(MenuBarProfile.always, "Always"), (.notDefault, "Not Default"), (.never, "Never")].map { setting, label in
        DropdownChoice(label: tr(label), on: settings.menuBar == setting) { actions.setMenuBarProfile(setting) }
      }
    default:
      // Each language is named in itself, so that either can be found from the other.
      [(nil, tr("Auto")), ("en", "English"), ("pl", "Polski")].map { language, label in
        DropdownChoice(label: label, on: settings.language == language) { actions.setLanguage(language) }
      }
    }
  }

  /// A setting's icon and name, with the keys it stands for, if any, written as key caps.
  private func label(_ icon: String, _ title: String, keys: [String] = []) -> some View {
    HStack(spacing: 8) {
      Image(systemName: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.key)
        .frame(width: 22, height: 22).background(Palette.lit, in: RoundedRectangle(cornerRadius: 6))
      Text(title).font(.system(size: 13)).foregroundStyle(Palette.text).lineLimit(1)
      HStack(spacing: 3) {
        ForEach(keys, id: \.self) { key in
          Text(key).font(.system(size: 11, weight: .medium)).foregroundStyle(Palette.key)
            .frame(minWidth: 18, minHeight: 18)
            .background(Palette.lit, in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.border, lineWidth: 0.5))
        }
      }
    }
  }

  /// A setting's line with the choice picked, which opens a menu of the others.
  private func dropdown(_ icon: String, _ title: String, note: String? = nil, id: String) -> some View {
    let open = settings.dropdown == id
    return HStack(spacing: 8) {
      label(icon, title)
      Spacer(minLength: 0)
      Button(action: { actions.openDropdown(open ? nil : id) }) {
        HStack(spacing: 5) {
          Text(choices(id).first(where: \.on)?.label ?? "").font(.system(size: 12, weight: .medium))
            .foregroundStyle(Palette.text)
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            .foregroundStyle(Palette.key)
        }
        .padding(.horizontal, 10).frame(height: DropdownMenu.itemHeight)
        .background(Palette.lit, in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .anchorPreference(key: DropdownAnchor.self, value: .bounds) { open ? $0 : nil }
    }
    .padding(.vertical, 3).contentShape(Rectangle())
    .help(note ?? "")
  }

  /// A setting's line and a switch, green while it is on. The whole line is the button.
  private func toggle(
    _ icon: String, _ title: String, keys: [String] = [], note: String? = nil, on: Bool,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        label(icon, title, keys: keys)
        Spacer(minLength: 0)
        Capsule().fill(on ? Palette.green : Palette.border).frame(width: 30, height: 18)
          .overlay(alignment: on ? .trailing : .leading) {
            Circle().fill(on ? Palette.panel : Palette.key).frame(width: 14, height: 14).padding(2)
          }
      }
      .padding(.vertical, 3).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(note ?? "")
  }
}

/// One of a dropdown's choices.
struct DropdownChoice {
  let label: String
  let on: Bool  // the one picked
  let choose: () -> Void
}

/// Where the open dropdown's button is, for its menu to be laid over it.
struct DropdownAnchor: PreferenceKey {
  static let defaultValue: Anchor<CGRect>? = nil
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) { value = value ?? nextValue() }
}

/// A dropdown's open menu, in the panel's colours: the choices, a tick by the one picked.
struct DropdownMenu: View {
  static let itemHeight: CGFloat = 24
  static let inset: CGFloat = 3

  let choices: [DropdownChoice]
  let width: CGFloat  // at least its button's
  let close: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(choices.indices, id: \.self) { index in
        DropdownItem(choice: choices[index]) {
          close()
          choices[index].choose()
        }
      }
    }
    .padding(Self.inset)
    .frame(minWidth: width)
    .fixedSize()
    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 9))
    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.border, lineWidth: 0.5))
    .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
  }
}

/// One choice in a dropdown's menu, lit under the pointer.
struct DropdownItem: View {
  let choice: DropdownChoice
  let action: () -> Void
  @ViewState private var hovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.green)
          .opacity(choice.on ? 1 : 0)
        Text(choice.label).font(.system(size: 12, weight: choice.on ? .medium : .regular))
          .foregroundStyle(choice.on ? Palette.text : Palette.key)
        Spacer(minLength: 0)
      }
      .padding(.leading, 8).padding(.trailing, 12).frame(height: DropdownMenu.itemHeight)
      .background(hovered ? Palette.lit : Color.clear, in: RoundedRectangle(cornerRadius: 6))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 }
  }
}

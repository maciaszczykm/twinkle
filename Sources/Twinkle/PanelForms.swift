// Forms replace the profile list, keeping the panel anchored under its menu bar item.
import AppKit
import SwiftUI

struct StudioField: View {
  let value: String
  let prompt: String
  var search = false
  let update: (String) -> Void
  @FocusState private var focused: Bool
  var body: some View {
    HStack {
      if search { Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted) }
      if stillPanel {
        Text(value.isEmpty ? prompt : value).foregroundStyle(value.isEmpty ? Palette.muted : Palette.text)
        Spacer()
      } else {
        TextField(prompt, text: Binding(get: { value }, set: update))
          .textFieldStyle(.plain).focused($focused)
          .onAppear { if !search { focused = true } }
          .accessibilityLabel(search ? prompt : tr("Profile name"))
        if search && !value.isEmpty {
          IconButton(symbol: "xmark.circle.fill", help: tr("Clear search")) { update("") }
        }
      }
    }.padding(.horizontal, 9).frame(height: 32)
      .background(Palette.lit, in: RoundedRectangle(cornerRadius: 7))
      .overlay {
        RoundedRectangle(cornerRadius: 7).strokeBorder(
          focused || (stillPanel && !search) ? Palette.green : Palette.border, lineWidth: 1)
      }
  }
}

struct DraftView: View {
  let draft: ProfileDraft
  let actions: PanelActions
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(tr("Profile name")).fontWeight(.medium)
      StudioField(value: draft.name, prompt: "studio", update: actions.editName)
      HStack(spacing: 20) {
        ForEach(draft.available, id: \.name) { app in
          let selected = draft.apps.contains(app.name)
          Button {
            actions.toggleDraftApp(app)
          } label: {
            HStack(spacing: 6) {
              Image(systemName: selected ? "checkmark.square.fill" : "square").foregroundStyle(
                selected ? Palette.green : Palette.muted)
              Text(app.name)
            }.frame(height: 26).contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
        }
      }
      Text(draft.problem ?? tr("Keeps its own sign-in and history. Sign in from a private browser window"))
        .font(.system(size: 12)).foregroundStyle(draft.problem == nil ? Palette.muted : Palette.red)
        .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 16) {
        Spacer()
        Button(tr("Cancel"), action: actions.back).buttonStyle(StudioButton())
        Button(tr("Create"), action: actions.createProfile).buttonStyle(StudioButton(primary: true)).disabled(
          !draft.ready)
      }.padding(.top, 6)
    }.padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 12)
  }
}

struct RemovalView: View {
  let removal: Removal
  let actions: PanelActions
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(removal.question).font(.system(size: 15, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
      Text(removal.row.who).foregroundStyle(Palette.muted)
      if let problem = removal.problem {
        Text(problem).foregroundStyle(Palette.red).fixedSize(horizontal: false, vertical: true)
      } else {
        Text(tr("Its sign-in, history and settings will be moved to the Trash")).fixedSize(
          horizontal: false, vertical: true)
        ForEach(removal.folders, id: \.self) { folder in
          let label = folder.replacingOccurrences(of: home, with: "~")
          Text(label).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(Palette.muted)
            .lineLimit(1).truncationMode(.middle).help(label)
        }
      }
      HStack(spacing: 16) {
        Spacer()
        Button(tr("Cancel"), action: actions.back).buttonStyle(StudioButton())
        Button(tr("Move to Trash"), action: actions.confirmRemoval)
          .buttonStyle(StudioButton(primary: true, destructive: true)).disabled(removal.running)
      }.padding(.top, 10)
    }.padding(12)
  }
}

struct SettingsView: View {
  let settings: PanelSettings
  let actions: PanelActions
  var menuTarget: MenuTarget?

  private func section(_ title: String, first: Bool = false) -> some View {
    Text(tr(title)).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.green)
      .padding(.top, first ? 6 : 16).accessibilityAddTraits(.isHeader)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      section("Startup", first: true)
      toggle(tr("Open at login"), on: settings.login, action: actions.toggleLogin)
      toggle(tr("Open panel"), keys: shortcutKeys, on: settings.shortcut, action: actions.toggleShortcut)
      if settings.conflict {
        Text(tr("The shortcut is already in use. Choose another shortcut in the other app")).foregroundStyle(
          Palette.red
        ).fixedSize(horizontal: false, vertical: true)
      }
      section("Appearance and language")
      dropdown(tr("Theme"), id: .theme)
      dropdown(tr("Profile in menu bar"), id: .menubar)
      dropdown(tr("Language"), id: .language)
      toggle(tr("Show app logos"), on: settings.logos, action: actions.toggleLogos)
      section("Data")
      toggle(tr("Get limits via Codex"), on: settings.askCodex, action: actions.toggleAskCodex)
      Text(tr(settings.askCodex ? "Codex contacts OpenAI for each profile" : "Only local Codex logs are used"))
        .font(.system(size: 12)).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
      Text(
        ["Twinkle", appVersion(), "·", tr("Not affiliated with Anthropic, OpenAI or Google")].compactMap { $0 }.joined(
          separator: " ")
      )
      .font(.system(size: 11.5)).foregroundStyle(Palette.muted).padding(.top, 14).fixedSize(
        horizontal: false, vertical: true)
    }.padding(.horizontal, 12).padding(.bottom, 12)
  }

  /// What a dropdown offers, by its id.
  func choices(_ id: SettingMenu) -> [StudioCommand] {
    switch id {
    case .theme:
      [(PanelTheme.system, "System"), (.light, "Light"), (.dark, "Dark")].map { theme, label in
        StudioCommand(title: tr(label), symbol: "checkmark", checked: settings.theme == theme) {
          actions.setTheme(theme)
        }
      }
    case .menubar:
      [(MenuBarProfile.always, "Always"), (.notDefault, "Except default"), (.never, "Never")].map { setting, label in
        StudioCommand(title: tr(label), symbol: "checkmark", checked: settings.menuBar == setting) {
          actions.setMenuBarProfile(setting)
        }
      }
    case .language:
      // Each language is named in itself, so that either can be found from the other.
      [(nil, tr("System")), ("pl", "Polski"), ("en", "English")].map { language, label in
        StudioCommand(title: label, symbol: "checkmark", checked: settings.language == language) {
          actions.setLanguage(language)
        }
      }
    }
  }

  private func dropdown(_ title: String, id: SettingMenu) -> some View {
    let items = choices(id)
    let picked = items.firstIndex { $0.checked == true } ?? 0
    let active = menuTarget == .setting(id)
    return HStack {
      Text(title).accessibilityHidden(true)
      Spacer()
      Button {
        actions.menu(.setting(id), picked)
      } label: {
        HStack(spacing: 9) {
          Text(items[picked].title).foregroundStyle(Palette.text)
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Palette.green)
        }.padding(.horizontal, 10).frame(height: 27)
          .background(active ? Palette.green.opacity(0.14) : Palette.lit, in: RoundedRectangle(cornerRadius: 7))
      }
      .buttonStyle(StudioButton()).accessibilityLabel(title).accessibilityValue(items[picked].title)
      .anchorPreference(key: MenuAnchor.self, value: .bounds) { active ? $0 : nil }
    }.frame(height: 35)
  }

  private func toggle(_ title: String, keys: [String] = [], on: Bool, action: @escaping () -> Void) -> some View {
    let label = keys.isEmpty ? title : "\(title) \(keys.joined())"
    return Button(action: action) {
      HStack(spacing: 8) {
        Text(title)
        if !keys.isEmpty {
          HStack(spacing: 3) {
            ForEach(keys, id: \.self) { key in
              Text(key).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Palette.text)
                .frame(minWidth: 18, minHeight: 18)
                .background(Palette.lit, in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Palette.border, lineWidth: 0.5))
            }
          }
        }
        Spacer()
        Capsule().fill(on ? Palette.green : Palette.muted.opacity(0.55)).frame(width: 34, height: 20)
          .overlay {
            Circle().fill(on ? Palette.panel : .white).frame(width: 16, height: 16).offset(x: on ? 7 : -7)
          }.animation(panelMoves ? .easeInOut(duration: 0.18) : nil, value: on)
      }.frame(height: 35).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityRepresentation { Toggle(label, isOn: Binding(get: { on }, set: { _ in action() })) }
  }
}

// Keep the command palette inside the panel, including for rows inside a scroll view.
import SwiftUI

enum MenuTarget: Equatable {
  case header
  case profile(String)
  case setting(SettingMenu)
}

enum SettingMenu: String, CaseIterable {
  case theme, menubar, language
}

struct MenuAnchor: PreferenceKey {
  static var defaultValue: Anchor<CGRect>? { nil }
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = value ?? nextValue()
  }
}

struct MoreButton: View {
  let help: String
  let target: MenuTarget
  let active: Bool
  let actions: PanelActions
  var body: some View {
    Button {
      actions.menu(target, nil)
    } label: {
      Image(systemName: "ellipsis").font(.system(size: 14))
        .frame(width: 28, height: 29)
        .foregroundStyle(active ? Palette.green : Palette.muted)
        .background(active ? Palette.green.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 7))
    }
    .buttonStyle(StudioButton()).help(help).accessibilityLabel(help)
    .anchorPreference(key: MenuAnchor.self, value: .bounds) { active ? $0 : nil }
  }
}

struct StudioCommand {
  let title: String
  let symbol: String
  var destructive = false
  var checked: Bool?
  let run: () -> Void
}

extension Row {
  func commands(favourite: Bool, actions: PanelActions) -> [StudioCommand] {
    var items = [
      StudioCommand(title: tr(favourite ? "Unpin" : "Pin"), symbol: favourite ? "pin.slash" : "pin") {
        actions.toggleFavourite(self)
      }
    ]
    if running {
      items.append(
        StudioCommand(title: tr("Quit"), symbol: "power") {
          actions.quitInstance(self)
        })
    } else if !profile.isDefault {
      items.append(
        StudioCommand(title: tr("Delete Profile…"), symbol: "trash", destructive: true) { actions.delete(self) })
    }
    return items
  }
}

struct CommandList: View {
  static let rowHeight: CGFloat = 27
  static let inset: CGFloat = 4
  let items: [StudioCommand]
  let target: MenuTarget
  let index: Int?
  let actions: PanelActions

  var body: some View {
    VStack(spacing: 0) {
      ForEach(items.indices, id: \.self) { i in
        let item = items[i]
        let tint = item.destructive ? Palette.red : Palette.green
        Button(role: item.destructive ? .destructive : nil) {
          actions.menu(nil, nil)
          item.run()
        } label: {
          HStack(spacing: 7) {
            Image(systemName: item.symbol).frame(width: 16)
              .opacity(item.checked == false ? 0 : 1)
              .accessibilityHidden(true)
            Text(item.title).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
          }.padding(.horizontal, 9).frame(minWidth: 105, minHeight: Self.rowHeight)
            .foregroundStyle(index == i || item.destructive || item.checked == true ? tint : Palette.text)
            .background(index == i ? tint.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits((item.checked ?? (index == i)) ? .isSelected : [])
        .onHover { inside in if inside && index != i { actions.menu(target, i) } }
      }
    }
    .font(.system(size: 13)).padding(Self.inset).fixedSize()
    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 10))
    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.border, lineWidth: 0.5))
    .shadow(color: .black.opacity(0.25), radius: 9, y: 3)
    .animation(panelMoves ? .easeOut(duration: 0.10) : nil, value: index)
  }
}

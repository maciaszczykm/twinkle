// The panel: header, rows, the open form if any, and the footer.

import AppKit
import SwiftUI

/// A small symbol button that lights up under the pointer.
struct IconButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  // Declared without @State: its macro needs Xcode, and this builds with the command line tools alone.
  private let hovered = State(initialValue: false)

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 13)).foregroundStyle(hovered.wrappedValue ? Palette.text : Palette.muted)
        .frame(width: 20, height: 20).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered.wrappedValue = $0 }
    .help(help)
  }
}

/// A key and what it does, for the footer.
struct KeyHint: View {
  let key: String
  let does: String

  var body: some View {
    HStack(spacing: 4) {
      Text(key).fontWeight(.medium).foregroundStyle(Palette.key)
      Text(does).foregroundStyle(Palette.muted)
    }
    .font(.system(size: 11)).lineLimit(1).fixedSize()
  }
}

struct PanelView: View {
  let sections: [PanelSection]
  let actions: PanelActions
  var selected: String? = nil  // the row picked with the keyboard
  var hoveredRow: String? = nil  // for snapshots
  var draft: ProfileDraft? = nil  // set while a new profile is being named
  var settings: PanelSettings? = nil  // set while the settings are shown
  var removal: Removal? = nil  // set while asking whether to delete a profile

  // The settings as they were when the panel was last drawn; see RowView.
  var starred: [String] = favourites
  var logos: Bool = showLogos

  private var rows: [(row: Row, icon: NSImage?)] { listed(sections, starred: starred) }

  private var summary: String {
    let count = rows.count
    let running = rows.filter(\.row.running).count
    if polish {
      // Polish has one form for 1, another for 2 to 4 (but not 12 to 14), and a third for the rest.
      func few(_ number: Int) -> Bool { (2...4).contains(number % 10) && !(12...14).contains(number % 100) }
      let accounts = count == 1 ? "konto" : few(count) ? "konta" : "kont"
      return "\(count) \(accounts) · \(running) \(few(running) ? "działają" : "działa")"
    }
    return "\(count) \(count == 1 ? "account" : "accounts") · \(running) running"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        HStack(alignment: .center, spacing: 5) {
          Image(nsImage: menuBarIcon()).renderingMode(.template).resizable().scaledToFit().frame(width: 15, height: 15)
          Text("Twinkle").font(.system(size: 15, weight: .medium))
        }
        .foregroundStyle(Palette.green)
        Spacer(minLength: 0)
        Text(summary).font(.system(size: 11)).foregroundStyle(Palette.muted)
      }
      .padding(.horizontal, 6).padding(.top, 4).padding(.bottom, 8)

      if rows.isEmpty {
        Text(tr("Claude and Codex are not installed."))
          .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(6)
      }
      VStack(spacing: 2) {
        ForEach(rows, id: \.row.id) { entry in
          RowView(
            row: entry.row, icon: entry.icon, selected: entry.row.id == selected,
            favourite: starred.contains(entry.row.id), showLogos: logos, actions: actions,
            hovered: entry.row.id == hoveredRow)
        }
      }

      Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      if let removal {
        RemovalView(removal: removal, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      } else if let draft {
        DraftView(draft: draft, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      } else if let settings {
        SettingsView(settings: settings, actions: actions)
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      }
      HStack(spacing: 10) {
        if removal != nil {
          KeyHint(key: "esc", does: tr("cancel"))
        } else if draft != nil {
          KeyHint(key: "↩", does: tr("create"))
          KeyHint(key: "esc", does: tr("cancel"))
        } else {
          // With the settings shown there is room for one hint more, not three.
          if settings == nil { KeyHint(key: "↑↓", does: tr("move")) }
          KeyHint(key: "↩", does: tr("open"))
          if settings != nil { KeyHint(key: "esc", does: tr("close")) }
        }
        Spacer(minLength: 0)
        HStack(spacing: 2) {
          IconButton(
            symbol: draft == nil ? "plus" : "xmark", help: tr(draft == nil ? "New Profile (⌘N)" : "Cancel"),
            action: actions.newProfile)
          IconButton(
            symbol: settings == nil || draft != nil ? "gearshape" : "xmark",
            help: tr(settings == nil || draft != nil ? "Settings (⌘,)" : "Close Settings"), action: actions.showSettings
          )
          IconButton(symbol: "power", help: tr("Quit Twinkle"), action: actions.quit)
        }
      }
      .padding(.leading, 6).padding(.trailing, 2).padding(.top, 6)
    }
    .padding(8)
    .frame(width: 296)
    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 14))
    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.border, lineWidth: 0.5) }
    .environment(\.colorScheme, .dark)
  }
}

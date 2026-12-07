// The panel: the card of the account in front, the other accounts as rows, the open form if
// any, and the footer.

import AppKit
import SwiftUI

/// A small symbol button that lights up under the pointer.
struct IconButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  @ViewState private var hovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 13)).foregroundStyle(hovered ? Palette.text : Palette.muted)
        .frame(width: 20, height: 20).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 }
    .help(help)
  }
}

/// Twinkle's sparkles and name, for the footer, in green that lightens along the name. Under the pointer the sparkles twinkle once:
/// the small one shrinks and comes back, as it does in the menu bar, while the pair swells and
/// tilts a little. Nothing moves when Reduce Motion is on.
struct TwinkleLogo: View {
  @ViewState private var startedAt: Date? = nil  // set while the twinkle plays
  private static let duration = 0.7

  var body: some View {
    TimelineView(.animation(paused: startedAt == nil)) { context in
      let played = startedAt.map { min(max(context.date.timeIntervalSince($0) / Self.duration, 0), 1) } ?? 0
      let swell = sin(.pi * played)
      HStack(alignment: .center, spacing: 5) {
        // The menu bar's frames up to 0.7 are the small sparkle's whole twinkle.
        Image(nsImage: menuBarFrame(app: nil, profile: nil, progress: 0.7 * played))
          .renderingMode(.template).resizable().scaledToFit().frame(width: 14, height: 14)
          .scaleEffect(1 + 0.18 * swell).rotationEffect(.degrees(14 * swell))
        Text("Twinkle").font(.system(size: 13, weight: .medium))
      }
    }
    .foregroundStyle(LinearGradient(colors: [Palette.green, hex(0xA7F3D0)], startPoint: .leading, endPoint: .trailing))
    .contentShape(Rectangle())
    .onHover { inside in
      guard inside, startedAt == nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
      let start = Date()
      startedAt = start
      // It plays to its end even if the pointer leaves, then rests until the next visit.
      DispatchQueue.main.asyncAfter(deadline: .now() + Self.duration + 0.05) {
        if startedAt == start { startedAt = nil }
      }
    }
  }
}

struct PanelView: View {
  let sections: [PanelSection]
  let actions: PanelActions
  var front: String? = nil  // the account whose window is in front, shown as a card
  var selected: String? = nil  // the row picked with the keyboard
  var hoveredRow: String? = nil  // for snapshots
  var draft: ProfileDraft? = nil  // set while a new profile is being named
  var settings: PanelSettings? = nil  // set while the settings are shown
  var removal: Removal? = nil  // set while asking whether to delete a profile

  // The settings as they were when the panel was last drawn; see RowView.
  var starred: [String] = favourites
  var logos: Bool = showLogos

  private var rows: [(row: Row, icon: NSImage?)] { listed(sections, starred: starred, front: front) }

  /// The account in front, which gets the card, and the rest, which are rows.
  private var card: (row: Row, icon: NSImage?)? { rows.first { $0.row.id == front } }
  private var others: [(row: Row, icon: NSImage?)] { rows.filter { $0.row.id != front } }

  /// A usage column no row has a limit for is left out.
  private var columns: UsageColumns { usageColumns(others.map(\.row)) }

  /// What stands over the rows: what they are, and which limit each usage column shows.
  private var heading: some View {
    HStack(spacing: 10) {
      Text(tr(card == nil ? "Accounts" : "Switch to"))
      Spacer(minLength: 0)
      if columns.short { Text(tr("5h")).frame(width: UsageColumn.width, alignment: .trailing) }
      if columns.week { Text(tr("Week")).frame(width: UsageColumn.width, alignment: .trailing) }
    }
    .font(.system(size: 10.5, weight: .semibold)).tracking(0.5).textCase(.uppercase)
    .foregroundStyle(Palette.label).lineLimit(1)
    .padding(.horizontal, 8).padding(.top, card == nil ? 4 : 10).padding(.bottom, 4)
  }

  /// The panel's fill. Under a card, a trace of the card's colour falls from the top edge.
  private var backdrop: some View {
    ZStack {
      Palette.panelFill
      if let card {
        RadialGradient(
          colors: [card.row.levelColor.opacity(0.08), .clear], center: .top, startRadius: 0, endRadius: 220)
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 14))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if rows.isEmpty {
        Text(tr("Claude and Codex are not installed."))
          .font(.system(size: 12)).foregroundStyle(Palette.muted).padding(6)
      }
      if let card {
        FrontCard(
          row: card.row, icon: card.icon, selected: card.row.id == selected,
          favourite: starred.contains(card.row.id), showLogos: logos, actions: actions,
          hovered: card.row.id == hoveredRow)
      }
      if !others.isEmpty {
        heading
        VStack(spacing: 2) {
          // Each row's bars fill a little after those of the row above, the card's first.
          ForEach(Array(others.enumerated()), id: \.element.row.id) { index, entry in
            RowView(
              row: entry.row, icon: entry.icon, selected: entry.row.id == selected,
              favourite: starred.contains(entry.row.id), showLogos: logos, actions: actions,
              hovered: entry.row.id == hoveredRow, columns: columns,
              delay: min(Double(index + 1) * 2 * Opening.step, 0.4))
          }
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
        SettingsView(settings: settings, actions: actions).zIndex(1)  // an open menu may reach over the footer
        Rectangle().fill(Palette.rule).frame(height: 0.5).padding(.top, 6)
      }
      HStack(spacing: 10) {
        TwinkleLogo()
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
    .frame(width: 340)
    .background { backdrop }
    .overlay {
      // The outline catches a little light along the top edge.
      RoundedRectangle(cornerRadius: 14).strokeBorder(
        LinearGradient(colors: [Color.white.opacity(0.16), Palette.border], startPoint: .top, endPoint: .center),
        lineWidth: 0.5)
    }
    // Rows and bars look up their text themselves, and SwiftUI does not draw a view again while what it
    // is given stays the same. A new language therefore builds them all anew.
    .id(polish)
    .environment(\.colorScheme, .dark)
  }
}

// Pulse Studio: the front window and the profile being inspected are independent.
import AppKit
import SwiftUI

struct IconButton: View {
  let symbol: String
  let help: String
  let action: () -> Void
  var body: some View {
    Button(action: action) { Image(systemName: symbol).font(.system(size: 14)) }
      .buttonStyle(StudioButton()).help(help).accessibilityLabel(help)
  }
}

struct PanelView: View {
  static let panelWidth: CGFloat = 440

  let sections: [PanelSection]
  let actions: PanelActions
  var menuTarget: MenuTarget?
  var menuIndex: Int?
  var front: String?
  var selected: String?
  var hoveredRow: String?
  var draft: ProfileDraft?
  var settings: PanelSettings?
  var removal: Removal?
  var starred: [String] = favourites
  var logos: Bool = showLogos
  var query = ""
  var refreshing = false
  var failure: String?
  var now = Date()
  var availableHeight: CGFloat = 760
  private var entries: [(row: Row, icon: NSImage?)] { listed(sections, starred: starred, query: query) }
  var commands: [StudioCommand] {
    guard let menuTarget else { return [] }
    switch menuTarget {
    case .setting(let id):
      guard let settings else { return [] }
      return SettingsView(settings: settings, actions: actions).choices(id)
    case .header:
      guard page == "list", entries.count == 1 && query.isEmpty, let row = entries.first?.row else { return [] }
      return row.commands(favourite: starred.contains(row.id), actions: actions)
    case .profile(let id):
      guard page == "list", let row = entries.first(where: { $0.row.id == id })?.row else { return [] }
      return row.commands(favourite: starred.contains(id), actions: actions)
    }
  }

  private var title: String? {
    if settings != nil { return tr("Settings") }
    if removal != nil { return tr("Delete profile") }
    if draft != nil { return tr("New profile") }
    if failure != nil { return tr("Couldn’t open profile") }
    return nil
  }
  var page: String {
    if settings != nil { return "settings" }
    if removal != nil { return "remove" }
    if draft != nil { return "new" }
    if failure != nil { return "failure" }
    return "list"
  }
  private var header: some View {
    HStack(spacing: 4) {
      if let title {
        IconButton(symbol: "chevron.left", help: tr("Back"), action: actions.back)
        Text(title).font(.system(size: 15, weight: .semibold))
        Spacer()
      } else {
        PulseMark().padding(.leading, 8)
        Text("Twinkle").font(.system(size: 16, weight: .semibold)).tracking(-0.45).padding(.leading, 4)
        Spacer()
        IconButton(symbol: "plus", help: tr("New Profile (⌘N)"), action: actions.newProfile).disabled(
          !sections.canCreateProfiles)
        IconButton(symbol: "gearshape", help: tr("Settings (⌘,)"), action: actions.showSettings)
        if query.isEmpty && entries.count == 1 {
          MoreButton(help: tr("More"), target: .header, active: menuTarget == .header, actions: actions)
        }
        IconButton(symbol: "power", help: tr("Quit Twinkle") + " (⌘Q)", action: actions.quit).padding(.leading, 4)
      }
    }.padding(.trailing, 3).frame(height: 30).padding(.bottom, 8)
  }
  @ViewBuilder private func profiles(_ rows: [(row: Row, icon: NSImage?)], selection: String?) -> some View {
    let columns = usageColumns(rows.map(\.row))
    HStack(spacing: 0) {
      Text(tr("Preview")).padding(.leading, 8)
      Spacer()
      if columns.short { Text(polish ? tr("5h") : "5 hr").frame(width: UsageColumns.shortWidth, alignment: .trailing) }
      if columns.week { Text(tr("Week")).frame(width: UsageColumns.weekWidth, alignment: .trailing) }
    }.padding(.trailing, 61).font(.system(size: 11.5, weight: .medium)).foregroundStyle(Palette.muted)
      .frame(height: 27).padding(.top, 6)
    let list = VStack(spacing: 3) {
      ForEach(rows, id: \.row.id) { entry in
        RowView(
          row: entry.row, icon: logos ? entry.icon : nil, selected: entry.row.id == selection,
          front: entry.row.id == front,
          favourite: starred.contains(entry.row.id), actions: actions, columns: columns,
          hovered: entry.row.id == hoveredRow, menuOpen: menuTarget == .profile(entry.row.id)
        )
        .id(entry.row.id)
      }
    }
    let limit = max(48, min(297, availableHeight - 411))
    if CGFloat(rows.count * 50 - 3) > limit && !stillPanel {
      ScrollViewReader { proxy in
        ScrollView { list }.frame(height: limit)
          .onChange(of: rows.map(\.row.id)) { if let selection { proxy.scrollTo(selection) } }
          .onChange(of: selection, initial: true) { _, id in if let id { proxy.scrollTo(id) } }
      }
    } else {
      list
    }
  }

  @ViewBuilder private var content: some View {
    let rows = entries
    let current = rows.first { $0.row.id == selected } ?? rows.first { $0.row.id == front } ?? rows.first
    let count = sections.reduce(0) { $0 + $1.rows.count }
    if title != nil && settings == nil && draft == nil { Divider() }
    if let settings {
      SettingsView(settings: settings, actions: actions, menuTarget: menuTarget)
    } else if let draft {
      DraftView(draft: draft, actions: actions)
    } else if let removal {
      RemovalView(removal: removal, actions: actions)
    } else if let failure, let row = current?.row {
      VStack(alignment: .leading, spacing: 12) {
        Text(row.heading(showLogos: false)).fontWeight(.semibold)
        Text(failure).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
        HStack {
          Spacer(); Button(tr("Try again")) { actions.open(row) }.buttonStyle(StudioButton(primary: true))
        }
      }.padding(12)
    } else if count == 0 {
      VStack(spacing: 8) {
        Image(systemName: "macwindow").font(.title2)
        Text(tr("No apps found")).fontWeight(.semibold)
        Text(tr("Install Claude, Codex or Gemini for Mac, or the Claude or Codex CLI")).foregroundStyle(Palette.muted)
      }.multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(25)
    } else {
      if count > 6 || !query.isEmpty {
        StudioField(value: query, prompt: tr("Profile, app or email"), search: true, update: actions.filter)
          .padding(.bottom, 8).padding(.horizontal, 4)
      }
      if let row = current?.row {
        // A preview never changes the list's origin, even for signed-out or stale accounts.
        let accounts = sections.flatMap(\.rows)
        let slots = min(3, accounts.map { $0.account.usage.count }.max() ?? 0)
        ProfileCard(
          row: row, icon: logos ? current?.icon : nil, front: row.id == front, actions: actions, slots: slots,
          reserveTimestamp: accounts.contains { $0.stale != nil },
          refreshing: refreshing && row.app.kind == .codex, now: now)
      }
      if count > 1 || !query.isEmpty {
        if rows.isEmpty {
          Text(tr("No results")).foregroundStyle(Palette.muted).padding(14)
        } else {
          profiles(rows, selection: current?.row.id)
        }
      }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      header
      content
        .keyframeAnimator(initialValue: CGFloat.zero, trigger: page) { view, shift in
          view.offset(x: panelMoves ? shift : 0)
        } keyframes: { _ in
          MoveKeyframe(page == "list" ? -5.0 : 5.0)
          CubicKeyframe(0, duration: 0.18)
        }
    }
    .font(.system(size: 13)).foregroundStyle(Palette.text).tint(Palette.green)
    .padding(8).frame(width: Self.panelWidth).fixedSize(horizontal: false, vertical: true)
    .background(Palette.panel, in: RoundedRectangle(cornerRadius: 18))
    .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Palette.border, lineWidth: 0.5) }
    .accessibilityHidden(menuTarget != nil)
    .overlayPreferenceValue(MenuAnchor.self) { anchor in
      if let anchor, let menuTarget {
        GeometryReader { geo in
          let button = geo[anchor]
          let below = button.maxY + 4
          let items = commands
          let height = CGFloat(items.count) * CommandList.rowHeight + 2 * CommandList.inset
          let picked = items.firstIndex { $0.checked == true }
          let y =
            picked.map { button.midY - (CGFloat($0) + 0.5) * CommandList.rowHeight - CommandList.inset }
            ?? (below + height < geo.size.height - 8 ? below : button.minY - height - 4)
          Color.clear.contentShape(Rectangle()).onTapGesture { actions.menu(nil, nil) }
          CommandList(items: items, target: menuTarget, index: menuIndex ?? picked, actions: actions)
            .frame(width: button.maxX, alignment: .trailing)
            .offset(y: max(8, min(y, geo.size.height - height - 8)))
        }
      }
    }
    .id(polish)
  }
}

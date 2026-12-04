// One account in the panel: as a row, or as the card of the account in front.

import AppKit
import SwiftUI

extension Row {
  /// How used up the account is, by its fullest limit. A single model's limit does not count.
  var level: Int { Palette.level(account.overallUsage.map(\.percent).max() ?? 0) }

  /// Green, amber or red, by how used up the account is.
  var levelColor: Color { [Palette.green, Palette.amber, Palette.red][level] }

  /// The account's email, or whether it is signed in when no email is known.
  var who: String { account.email ?? tr(account.signedIn ? "Signed in" : "Not signed in") }

  /// The profile's name. Without its logo, the app is named in front of it.
  func heading(showLogos: Bool) -> String { showLogos ? profile.title : "\(app.name) · \(profile.title)" }

  /// Tooltip: what does not fit in the row.
  var details: String {
    var parts = [
      polish ? "\(app.name), profil \(profile.title)" : "\(app.name), \(profile.title) profile",
      tr(running ? "running" : "not running"),
    ]
    if let email = account.email { parts.insert(email, at: 0) }
    if account.email == nil, account.signedIn {
      parts.append(tr("sign in to Claude Code with this profile to see its email and plan"))
    }
    if let asOf = account.usageAsOf, Date().timeIntervalSince(asOf) > 15 * 60 {
      let formatter = Calendar.current.isDateInToday(asOf) ? timeOnly : dayAndTime
      parts.append((polish ? "użycie odczytane " : "usage updated ") + formatter.string(from: asOf))
    }
    return parts.joined(separator: ", ")
  }
}

/// What a tooltip says of one usage limit: its name, how much is used and when it resets.
func usageHelp(_ window: UsageWindow) -> String {
  let length =
    window.isWeek
    ? tr("Weekly") : polish && window.label.hasSuffix("h") ? "\(window.label.dropLast()) godz." : window.label
  let name = [length, window.model].compactMap { $0 }.joined(separator: " · ")
  return ["\(name) \(Int(window.percent.rounded()))%", window.caption].compactMap { $0 }.joined(separator: " · ")
}

/// A usage bar: a track, filled to the percentage in green, amber or red. It fills as the panel
/// opens, `delay` after the first bar does, and a red one glows.
struct UsageBar: View {
  let percent: Double
  let width: CGFloat
  var height: CGFloat = 4
  var delay: Double = 0
  @ViewState private var filled = !panelMoves

  var body: some View {
    let level = Palette.level(percent)
    ZStack(alignment: .leading) {
      Capsule().fill(Color.white.opacity(0.12)).frame(width: width, height: height)
      Capsule().fill(Palette.bar(level))
        .frame(width: filled ? width * min(max(percent, 0), 100) / 100 : 0, height: height)
        .modifier(Breathing(color: Palette.red, on: level == 2))
    }
    .onAppear {
      guard !filled else { return }
      withAnimation(.easeOut(duration: Opening.fill).delay(Opening.start + delay)) { filled = true }
    }
  }
}

/// One usage limit in a row, over a bar: the time left until it resets at the bar's start and
/// the percentage used at its end, so that both line up down the rows. Which limit it is stands
/// above the column. The slot is kept when the account has no such limit.
struct UsageColumn: View {
  let window: UsageWindow?
  var labelColor = Palette.label
  var delay: Double = 0
  static let width: CGFloat = 58

  var body: some View {
    VStack(alignment: .trailing, spacing: 4) {
      if let window {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
          // Without a known reset time the percentage stands alone.
          Text(window.timeLeft() ?? "").foregroundStyle(labelColor)
          Spacer(minLength: 0)
          Text("\(Int(window.percent.rounded()))%").fontWeight(.medium).foregroundStyle(Palette.text)
        }
        .font(.system(size: 11.5)).monospacedDigit().lineLimit(1)
        UsageBar(percent: window.percent, width: Self.width, delay: delay)
      }
    }
    .frame(width: Self.width, alignment: .trailing)
    .help(window.map(usageHelp) ?? "")
  }
}

/// One usage limit on the card: its name and reset time, the percentage, a bar as wide as the
/// card, and how usage stands against time. A tick on the bar marks how much of the window has
/// passed; it and the line below are left out when the reset time is not known. The tick lands
/// once the bar has filled.
struct PaceBar: View {
  let window: UsageWindow
  var labelColor = Palette.label
  var delay: Double = 0
  private static let height: CGFloat = 6
  @ViewState private var landed = !panelMoves

  var body: some View {
    // The bar's frame is as tall as its tick, so little more is needed around it.
    VStack(alignment: .leading, spacing: 1) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        (Text(window.title).fontWeight(.medium).foregroundStyle(Palette.text)
          + Text(window.resetNote().map { " · \($0)" } ?? "").foregroundStyle(labelColor))
          .lineLimit(1)
        Spacer(minLength: 0)
        Text("\(Int(window.percent.rounded()))%").fontWeight(.semibold).monospacedDigit().foregroundStyle(Palette.text)
      }
      .font(.system(size: 12))
      GeometryReader { space in
        ZStack(alignment: .leading) {
          UsageBar(percent: window.percent, width: space.size.width, height: Self.height, delay: delay)
          if let passed = window.passed() {
            RoundedRectangle(cornerRadius: 1).fill(Palette.text).frame(width: 2, height: 12)
              .offset(x: min(max(space.size.width * passed - 1, 0), space.size.width - 2), y: landed ? 0 : -5)
              .opacity(landed ? 1 : 0)
          }
        }
        .frame(height: 12)
      }
      .frame(height: 12)
      if let note = window.paceNote() {
        Text(note).font(.system(size: 11)).foregroundStyle(labelColor).lineLimit(1).minimumScaleFactor(0.8)
      }
    }
    .help(usageHelp(window))
    .onAppear {
      guard !landed else { return }
      withAnimation(.easeOut(duration: 0.2).delay(Opening.start + delay + Opening.fill - 0.1)) { landed = true }
    }
  }
}

/// The account's plan, in an outlined chip. On a tinted row or card it takes that tint.
struct PlanChip: View {
  let plan: String
  var tint: Int? = nil  // the usage level it is tinted by, when it stands on a tint

  private var text: Color {
    tint.map { [Palette.runningKey, Palette.runningAmberKey, Palette.runningRedKey][$0] } ?? Palette.key
  }
  private var outline: Color {
    tint.map { [Palette.green, Palette.amber, Palette.red][$0].opacity(0.45) } ?? Palette.chip
  }

  var body: some View {
    Text(plan).font(.system(size: 10, weight: .medium)).foregroundStyle(text).lineLimit(1)
      .padding(.horizontal, 4).padding(.vertical, 0.5)
      .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(outline, lineWidth: 1) }
      .fixedSize()
  }
}

/// What stands at the start of an account: the app's logo with a dot on its corner while it is
/// running, or, with logos off, the dot alone: filled while running, a hollow ring while not.
/// A running dot gives off a light in its colour, which breathes.
struct AppMark: View {
  let row: Row
  let icon: NSImage?
  let showLogos: Bool
  let size: CGFloat
  let backdrop: Color  // cuts the dot out of the logo

  var body: some View {
    if showLogos {
      ZStack(alignment: .bottomTrailing) {
        Group {
          if let icon { Image(nsImage: icon).resizable() }
        }
        .frame(width: size, height: size)
        if row.running {
          ZStack {
            Circle().fill(backdrop).frame(width: 10, height: 10)
            Circle().fill(row.levelColor).frame(width: 7, height: 7).modifier(Breathing(color: row.levelColor))
          }
        }
      }
    } else {
      Group {
        if row.running {
          Circle().fill(row.levelColor).frame(width: 7, height: 7)
            .background { Circle().fill(row.levelColor.opacity(0.18)).frame(width: 13, height: 13) }
            .modifier(Breathing(color: row.levelColor))
        } else {
          Circle().strokeBorder(Palette.muted.opacity(0.7), lineWidth: 1).frame(width: 7, height: 7)
        }
      }
      .frame(width: 7, height: 24)
    }
  }
}

/// The profile's name, its plan and a star for a favourite, over the account's email.
struct AccountText: View {
  let row: Row
  let favourite: Bool
  let showLogos: Bool
  var nameSize: CGFloat = 13
  var nameWeight: Font.Weight = .medium
  var secondary = Palette.muted
  var tint: Int? = nil  // the usage level of the tint it stands on, if any

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack(spacing: 6) {
        Text(row.heading(showLogos: showLogos)).font(.system(size: nameSize, weight: nameWeight))
          .foregroundStyle(Palette.text).lineLimit(1).truncationMode(.tail)
        if let plan = row.account.plan { PlanChip(plan: plan, tint: tint) }
        if favourite {
          Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Palette.amber)
        }
      }
      Text(row.who).font(.system(size: 11)).foregroundStyle(secondary).lineLimit(1).truncationMode(.tail)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// What can be done to an account besides opening it, shown under the pointer: make it a
/// favourite, quit it while it is running, delete it while it is not. The default profile stays.
struct RowActions: View {
  let row: Row
  let favourite: Bool
  let actions: PanelActions

  var body: some View {
    HStack(spacing: 4) {
      RowAction(
        symbol: favourite ? "star.fill" : "star", tint: favourite ? Palette.amber : nil, lit: Palette.amber,
        help: tr(favourite ? "Remove from Favourites" : "Add to Favourites")
      ) { actions.toggleFavourite(row) }
      if row.running {
        RowAction(
          symbol: "xmark.circle", tint: nil, lit: Palette.text, help: (polish ? "Zakończ " : "Quit ") + row.app.name
        ) {
          actions.quitInstance(row)
        }
      } else if !row.profile.isDefault {
        RowAction(symbol: "trash", tint: nil, lit: Palette.red, help: tr("Delete Profile…")) { actions.delete(row) }
      }
    }
  }
}

/// One account as a row: its mark, the profile and its plan over the email, and a column per
/// usage limit. A running row is tinted by its usage, fading out towards its end. Under the
/// pointer the row lights up and leans a little to the right, and the less common actions
/// appear where the usage is.
struct RowView: View {
  let row: Row
  let icon: NSImage?
  let selected: Bool
  let actions: PanelActions
  @ViewState private var hovered: Bool

  // Settings are handed in, not read from here, so that a change to one redraws the row at once.
  let favourite: Bool
  let showLogos: Bool

  var columns = UsageColumns()  // the usage columns the panel shows
  var delay: Double = 0  // how long after the panel's first bar this row's bars fill

  init(
    row: Row, icon: NSImage?, selected: Bool, favourite: Bool, showLogos: Bool, actions: PanelActions,
    hovered: Bool = false, columns: UsageColumns = UsageColumns(), delay: Double = 0
  ) {
    self.columns = columns
    self.delay = delay
    self.favourite = favourite
    self.showLogos = showLogos
    self.row = row
    self.icon = icon
    self.selected = selected
    self.actions = actions
    _hovered = ViewState(wrappedValue: hovered)
  }

  private var lit: Bool { selected || hovered }

  /// What a logo's dot is cut out with: close to the row's fill where the logo stands.
  private var backdrop: Color {
    row.running
      ? [Palette.running, Palette.runningAmber, Palette.runningRed][row.level] : lit ? Palette.lit : Palette.panel
  }

  /// A running row's tint, a little brighter while lit; any other row is filled only while lit.
  private var background: some View {
    ZStack {
      if row.running {
        RoundedRectangle(cornerRadius: 8).fill(Palette.rowTint(row.level))
        RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(lit ? 0.06 : 0))
      } else {
        RoundedRectangle(cornerRadius: 8).fill(Palette.lit.opacity(lit ? 1 : 0))
      }
    }
  }

  /// Secondary text, leaning towards a running row's tint.
  private func secondary(_ plain: Color) -> Color {
    row.running ? [Palette.runningMuted, Palette.runningAmberMuted, Palette.runningRedMuted][row.level] : plain
  }

  var body: some View {
    Button(action: { actions.open(row) }) {
      HStack(spacing: 10) {
        AppMark(row: row, icon: icon, showLogos: showLogos, size: 28, backdrop: backdrop)
        AccountText(
          row: row, favourite: favourite, showLogos: showLogos, secondary: secondary(Palette.muted),
          tint: row.running ? row.level : nil)
        Group {
          if !row.account.signedIn {
            Text(tr("Sign in")).font(.system(size: 11)).foregroundStyle(Palette.key)
          } else {
            HStack(spacing: 10) {
              if columns.short {
                UsageColumn(
                  window: row.account.overallUsage.first { !$0.isWeek }, labelColor: secondary(Palette.label),
                  delay: delay)
              }
              if columns.week {
                UsageColumn(
                  window: row.account.overallUsage.first(where: \.isWeek), labelColor: secondary(Palette.label),
                  delay: delay + Opening.step)
              }
            }
          }
        }
        // Never narrower than one column: "Sign in" and the row's buttons stand here too.
        .frame(width: max(columns.width, UsageColumn.width), alignment: .trailing)
        .opacity(hovered ? 0 : 1)  // the row's buttons take the usage's place
      }
      .offset(x: lit ? 2 : 0)
      .padding(.horizontal, 8).padding(.vertical, 7)
      .background { background }
      .contentShape(Rectangle())
      .animation(panelMoves ? .easeOut(duration: 0.15) : nil, value: lit)
    }
    .buttonStyle(.plain)
    .disabled(!row.hasDesktopApp)
    .help(row.details)
    // Beside the button, not inside it, so that their clicks are their own. They stand where
    // the usage is, which is hidden meanwhile.
    .overlay(alignment: .trailing) {
      if hovered { RowActions(row: row, favourite: favourite, actions: actions).padding(.trailing, 6) }
    }
    .onHover { hovered = $0 }
  }
}

/// The account whose window is in front, as a card above the rows: outlined in the colour of
/// its usage and tinted the same way, both fading towards the far corner, with each limit
/// written out and set against the time that has passed.
struct FrontCard: View {
  let row: Row
  let icon: NSImage?
  let selected: Bool
  let actions: PanelActions
  @ViewState private var hovered: Bool

  let favourite: Bool
  let showLogos: Bool

  init(
    row: Row, icon: NSImage?, selected: Bool, favourite: Bool, showLogos: Bool, actions: PanelActions,
    hovered: Bool = false
  ) {
    self.favourite = favourite
    self.showLogos = showLogos
    self.row = row
    self.icon = icon
    self.selected = selected
    self.actions = actions
    _hovered = ViewState(wrappedValue: hovered)
  }

  private var lit: Bool { selected || hovered }

  /// What a logo's dot is cut out with: close to the card's fill where the logo stands.
  private var backdrop: Color { [Palette.running, Palette.runningAmber, Palette.runningRed][row.level] }

  /// The card is tinted by the account's fullest limit, like a running row, and brighter while lit.
  private var background: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 10).fill(Palette.cardTint(row.level))
      RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(lit ? 0.05 : 0))
    }
  }

  /// Secondary text, leaning towards the card's tint.
  private var secondary: Color {
    [Palette.runningMuted, Palette.runningAmberMuted, Palette.runningRedMuted][row.level]
  }

  var body: some View {
    Button(action: { actions.open(row) }) {
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 10) {
          AppMark(row: row, icon: icon, showLogos: showLogos, size: 34, backdrop: backdrop)
          AccountText(
            row: row, favourite: favourite, showLogos: showLogos, nameSize: 15, nameWeight: .semibold,
            secondary: secondary, tint: row.level)
        }
        if !row.account.signedIn {
          Text(tr("Sign in")).font(.system(size: 11)).foregroundStyle(Palette.key)
        } else {
          ForEach(Array(row.account.usage.enumerated()), id: \.element.id) { entry in
            PaceBar(window: entry.element, labelColor: secondary, delay: Double(entry.offset) * Opening.step)
          }
        }
      }
      .padding(12)
      .background { background }
      .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.cardOutline(row.level), lineWidth: 1) }
      .contentShape(Rectangle())
      .animation(panelMoves ? .easeOut(duration: 0.15) : nil, value: lit)
    }
    .buttonStyle(.plain)
    .disabled(!row.hasDesktopApp)
    .help(row.details)
    // In the card's corner, beside the button, so that their clicks are their own.
    .overlay(alignment: .topTrailing) {
      if hovered { RowActions(row: row, favourite: favourite, actions: actions).padding(8) }
    }
    .onHover { hovered = $0 }
  }
}

/// One of a row's actions: a small symbol that takes its colour under the pointer.
struct RowAction: View {
  let symbol: String
  let tint: Color?  // its colour at rest, when not the usual grey
  let lit: Color
  let help: String
  let action: () -> Void
  @ViewState private var hovered = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 13))
        .foregroundStyle(hovered ? lit : tint ?? Palette.key)
        .frame(width: 24, height: 24).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered = $0 }
    .help(help)
  }
}

// One account's row in the panel.

import AppKit
import SwiftUI

/// One usage limit as a line: the time left until it resets, a bar, and the percentage used.
/// Which limit it is, 5 hours or weekly, is in the tooltip.
struct BarView: View {
  let window: UsageWindow
  var labelColor = Palette.label
  static let width: CGFloat = 87
  private static let barWidth: CGFloat = 36

  private var color: Color { [Palette.green, Palette.amber, Palette.red][Palette.level(window.percent)] }
  private var percent: Int { Int(window.percent.rounded()) }

  /// The window's name, for the tooltip.
  private var name: String {
    if window.label == "Week" { return tr("Weekly") }
    return polish && window.label.hasSuffix("h") ? "\(window.label.dropLast()) godz." : window.label
  }

  /// Time until the window resets, in its largest whole unit. Its slot is kept when it is not
  /// known, so that bars and numbers line up on every row: Claude's saved reading has no reset times.
  private var timeLeft: String? {
    guard let resetsAt = window.resetsAt else { return nil }
    let minutes = max(Int(resetsAt.timeIntervalSinceNow / 60), 1)
    let hours = minutes / 60
    let days = hours / 24
    // One letter per unit; in Polish an hour is "g", for godzina.
    return minutes < 60 ? "\(minutes)m" : hours < 24 ? "\(hours)\(polish ? "g" : "h")" : "\(days)d"
  }

  var body: some View {
    HStack(spacing: 5) {
      Text(timeLeft ?? "").font(.system(size: 11)).monospacedDigit().foregroundStyle(labelColor)
        .lineLimit(1).minimumScaleFactor(0.8).frame(width: 23, alignment: .trailing)
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.12)).frame(width: Self.barWidth, height: 4)
        Capsule().fill(color).frame(width: Self.barWidth * min(max(window.percent, 0), 100) / 100, height: 4)
      }
      Text("\(percent)").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Palette.text)
        .lineLimit(1).minimumScaleFactor(0.8).frame(width: 18, alignment: .trailing)
    }
    .help(["\(name) \(percent)%", window.caption].compactMap { $0 }.joined(separator: " · "))
  }
}

/// One account: the app's icon with a green dot while it is running, the account and its plan,
/// and a bar per usage limit. A running row is tinted green.
/// The less common actions appear under the pointer.
struct RowView: View {
  let row: Row
  let icon: NSImage?
  let selected: Bool
  let actions: PanelActions
  private let hovered: State<Bool>  // see IconButton for why this is not @State

  // Settings are handed in, not read from here, so that a change to one redraws the row at once.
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
    self.hovered = State(initialValue: hovered)
  }

  private var background: Color {
    let lit = selected || hovered.wrappedValue
    if row.running {
      return [
        [Palette.running, Palette.runningLit], [Palette.runningAmber, Palette.runningAmberLit],
        [Palette.runningRed, Palette.runningRedLit],
      ][level][lit ? 1 : 0]
    }
    return lit ? Palette.lit : Palette.panel
  }

  /// How used up the account is, by its fullest limit.
  private var level: Int { Palette.level(row.account.usage.map(\.percent).max() ?? 0) }

  /// The running dot takes the colour of the row's tint.
  private var dotColor: Color { [Palette.green, Palette.amber, Palette.red][level] }

  /// Secondary text, leaning towards a running row's tint.
  private func secondary(_ plain: Color) -> Color {
    row.running ? [Palette.runningMuted, Palette.runningAmberMuted, Palette.runningRedMuted][level] : plain
  }

  private var subtitle: String {
    // Without its logo, the app is named here.
    [showLogos ? nil : row.app.name, row.profile.title, row.account.plan].compactMap { $0 }
      .joined(separator: " · ")
  }

  /// Tooltip: what does not fit in the row.
  private var details: String {
    var parts = [
      polish ? "\(row.app.name), profil \(row.profile.title)" : "\(row.app.name), \(row.profile.title) profile",
      tr(row.running ? "running" : "not running"),
    ]
    if let email = row.account.email { parts.insert(email, at: 0) }
    if row.account.email == nil, row.account.signedIn {
      parts.append(tr("sign in to Claude Code with this profile to see its email and plan"))
    }
    if let asOf = row.account.usageAsOf, Date().timeIntervalSince(asOf) > 15 * 60 {
      let formatter = Calendar.current.isDateInToday(asOf) ? timeOnly : dayAndTime
      parts.append((polish ? "użycie odczytane " : "usage updated ") + formatter.string(from: asOf))
    }
    return parts.joined(separator: ", ")
  }

  /// Stands in for the logo tile when logos are off: green while running, a hollow ring while not.
  private var status: some View {
    Group {
      if row.running {
        Circle().fill(dotColor).frame(width: 7, height: 7)
      } else {
        Circle().strokeBorder(Palette.muted.opacity(0.7), lineWidth: 1).frame(width: 7, height: 7)
      }
    }
    .frame(width: 12, height: 24)
  }

  private var tile: some View {
    ZStack(alignment: .bottomTrailing) {
      Group {
        if let icon { Image(nsImage: icon).resizable() }
      }
      .frame(width: 28, height: 28)
      if row.running {
        // The dot sits on the logo's corner, ringed in the row's colour to cut it out of the logo.
        ZStack {
          Circle().fill(background).frame(width: 10, height: 10)
          Circle().fill(dotColor).frame(width: 7, height: 7)
        }
        .offset(x: 0, y: 0)
      }
    }
  }

  var body: some View {
    Button(action: { actions.open(row) }) {
      HStack(spacing: 8) {
        if showLogos { tile } else { status }
        VStack(alignment: .leading, spacing: 1) {
          Text(row.account.email ?? tr(row.account.signedIn ? "Signed in" : "Not signed in"))
            .font(.system(size: 12)).foregroundStyle(Palette.text).lineLimit(1).truncationMode(.tail)
          HStack(spacing: 4) {
            Text(subtitle).font(.system(size: 11)).foregroundStyle(secondary(Palette.muted))
              .lineLimit(1)
            if favourite {
              Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Palette.amber)
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Group {
          if !row.account.signedIn {
            Text(tr("Sign in")).font(.system(size: 11)).foregroundStyle(Palette.key)
          } else {
            VStack(spacing: 3) {
              ForEach(row.account.usage, id: \.label) { BarView(window: $0, labelColor: secondary(Palette.label)) }
            }
          }
        }
        .frame(width: BarView.width, alignment: .trailing)
        .opacity(hovered.wrappedValue ? 0 : 1)  // the row's buttons take the usage's place
      }
      .padding(6)
      .background(background, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!row.hasDesktopApp)
    .help(details)
    // Beside the button, not inside it, so that their clicks are their own. They stand where
    // the usage is, which is hidden meanwhile.
    .overlay(alignment: .trailing) {
      if hovered.wrappedValue { rowActions.padding(.trailing, 6) }
    }
    .onHover { hovered.wrappedValue = $0 }
  }

  /// What can be done to the row besides opening it, shown under the pointer: make it a
  /// favourite, quit it while it is running, delete it while it is not. The default profile stays.
  private var rowActions: some View {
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

/// One of a row's actions: a small symbol that takes its colour under the pointer.
struct RowAction: View {
  let symbol: String
  let tint: Color?  // its colour at rest, when not the usual grey
  let lit: Color
  let help: String
  let action: () -> Void
  private let hovered = State(initialValue: false)

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol).font(.system(size: 13))
        .foregroundStyle(hovered.wrappedValue ? lit : tint ?? Palette.key)
        .frame(width: 24, height: 24).contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovered.wrappedValue = $0 }
    .help(help)
  }
}

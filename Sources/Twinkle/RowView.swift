// One account in the panel: as a row, or as the card of the account in front.

import AppKit
import SwiftUI

extension Row {
  /// The account's email, or whether it is signed in when no email is known.
  var who: String {
    if app.kind == .gemini { return "" }
    return account.email ?? tr(account.signedIn ? "Signed in" : "Not signed in")
  }

  var plan: String? {
    guard let name = account.plan?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
    return name
  }

  /// The profile's name. Without its logo, the app is named in front of it.
  func heading(showLogos: Bool) -> String { showLogos ? profile.title : "\(app.name) · \(profile.title)" }

  /// Tooltip: what does not fit in the row.
  var details: String {
    var parts = [
      polish ? "\(app.name), profil \(profile.title)" : "\(app.name), \(profile.title) profile",
      tr(running ? "running" : "not running"),
    ]
    if let plan { parts.insert(plan, at: 0) }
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

extension Row {
  func status(front: Bool) -> String {
    if !hasDesktopApp { return tr("CLI only") }
    return tr(front ? "Frontmost" : running ? "Running" : "Closed")
  }
  var source: String {
    if app.kind == .gemini { return app.name }
    if app.kind == .claude { return account.usage.contains { $0.resetsAt != nil } ? "Claude · Claude Code" : "Claude" }
    return account.usageAsOf != nil && liveCodexUsage[profile.configDir] == nil ? tr("Codex log") : "Codex"
  }
  var stale: String? {
    guard let date = account.usageAsOf, Date().timeIntervalSince(date) > 900 else { return nil }
    let formatter = Calendar.current.isDateInToday(date) ? timeOnly : dayAndTime
    return tr("Updated") + " " + formatter.string(from: date)
  }
}

extension UsageWindow {
  var compactTitle: String {
    let name = label == "5h" ? (polish ? "5 godz." : "5 hr") : isWeek ? tr("Week") : title
    return [model, name].compactMap { $0 }.joined(separator: " · ")
  }
  func countdown(at now: Date) -> String {
    guard let resetsAt else { return resetNote(at: now) == nil ? "" : tr("Reset complete") }
    if resetsAt <= now { return tr("Awaiting data") }
    if isWeek || resetsAt.timeIntervalSince(now) >= 86400 { return dayAndTime.string(from: resetsAt) }
    let minutes = Int(ceil(resetsAt.timeIntervalSince(now) / 60))
    let hours = minutes / 60
    var units: [String] = []
    if hours > 0 { units.append("\(hours)" + (polish ? " godz." : "h")) }
    if minutes % 60 != 0 { units.append("\(minutes%60)" + (polish ? " min" : "m")) }
    return (polish ? "za " : "in ") + units.joined(separator: " ")
  }
  func remaining(at now: Date) -> String {
    let left = max(0, 100 - Int(percent.rounded()))
    return [elapsedText(at: now), polish ? "Pozostało \(left)% limitu" : "\(left)% remaining"].compactMap { $0 }.joined(
      separator: " · ")
  }
  func elapsedText(at now: Date) -> String? {
    guard let fraction = passed(at: now) else { return nil }
    let p = Int((fraction * 100).rounded())
    return polish ? "Minęło \(p)% czasu" : "\(p)% elapsed"
  }
}

struct UsageLine: View {
  @Environment(\.surfaceColors) private var colors
  let window: UsageWindow
  let expanded: Bool
  let now: Date
  let profileID: String
  let driftIndex: Int
  @ViewState private var renewal = 0
  @ViewState private var hovered = false
  @ViewState private var wave = 0.0
  @ViewState private var lastWave = Date.distantPast
  @Environment(\.accessibilityReduceMotion) private var reduce

  private func play() {
    guard panelMoves && !reduce else { return }
    guard Date().timeIntervalSince(lastWave) > 0.4 else { return }
    lastWave = Date()
    withAnimation(.easeInOut(duration: 0.54)) { wave += 1 }
  }
  var body: some View {
    let warning = Palette.warning(window.percent)
    let reset = window.countdown(at: now)
    let value = "\(Int(window.percent.rounded()))%"
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text(value).font(.system(size: 21, weight: .semibold)).tracking(-0.65)
          .foregroundStyle(warning ? colors.red : colors.text)
          .frame(width: 55, alignment: .leading).minimumScaleFactor(0.82)
        Text(window.compactTitle).font(.system(size: 12.5, weight: .medium))
        Spacer(minLength: 0)
        Text(hovered ? window.elapsedText(at: now) ?? tr("Unknown reset time") : reset).font(.system(size: 12))
          .foregroundStyle(
            hovered ? colors.green : colors.muted
          )
          .layoutPriority(1)
      }.lineLimit(1).frame(height: 25)
      Meter(percent: window.percent, elapsed: window.passed(at: now), wave: wave)
        .animation(panelMoves && !reduce ? .easeInOut(duration: 0.44) : nil, value: window.percent)
        .background(alignment: .bottom) {
          Drift(percent: window.percent, index: driftIndex).id(renewal).id(profileID)
        }
        .onAppear(perform: play)
        .onChange(of: profileID) { play() }
        .onChange(of: window.resetsAt) { old, new in
          if let old, old <= now, new != old {
            renewal += 1
            play()
          }
        }
      if expanded {
        Text(window.remaining(at: now)).font(.system(size: 11.5)).foregroundStyle(colors.muted).padding(.top, 3)
      }
    }.monospacedDigit().contentShape(Rectangle()).onHover { hovered = $0 }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel([window.compactTitle, value, reset, window.remaining(at: now)].joined(separator: ", "))
      .accessibilityHint(window.paceNote(at: now) ?? "")
      .help([usageHelp(window), window.remaining(at: now)].joined(separator: " · "))
  }
}

struct ProfileCard: View {
  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  private var limelight: Bool { scheme == .light }
  private var colors: SurfaceColors {
    guard limelight else { return .defaultValue }
    if contrast == .increased {
      let base = SurfaceColors.limelight
      return SurfaceColors(
        panel: base.panel, text: .white, muted: .white, green: base.green, red: base.red, track: .white)
    }
    return .limelight
  }

  let row: Row
  let icon: NSImage?
  let front: Bool
  let actions: PanelActions
  let slots: Int
  let reserveTimestamp: Bool
  let refreshing: Bool
  let now: Date

  // 12 pt inset, 44 pt per meter and 6 pt between them.
  private var readingHeight: CGFloat { slots == 0 ? 55 : CGFloat(slots * 50 + 6) }

  @ViewBuilder private var readings: some View {
    let showPace = slots > row.account.usage.count
    if row.account.usage.isEmpty {
      VStack(alignment: .leading, spacing: 5) {
        if refreshing && row.account.signedIn {
          Text(tr("Updating…")).fontWeight(.medium)
        } else {
          Text(
            tr(
              row.account.signedIn
                ? "No usage data for this profile yet"
                : row.hasDesktopApp ? "Open the desktop app to sign in" : "Sign in using the command line")
          )
          .font(.system(size: 12.5)).foregroundStyle(colors.muted)
        }
      }.frame(minHeight: 55)
    } else {
      VStack(spacing: showPace ? 22 : 6) {
        ForEach(row.account.usage.indices, id: \.self) { i in
          UsageLine(
            window: row.account.usage[i], expanded: showPace, now: now, profileID: row.id,
            driftIndex: i)
        }
      }.padding(.top, 12)
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        if let icon {
          Image(nsImage: icon).resizable().frame(width: 38, height: 38).accessibilityLabel(row.app.name)
        }
        VStack(alignment: .leading, spacing: 0) {
          Text(row.heading(showLogos: icon != nil)).font(.system(size: 16, weight: .semibold)).tracking(-0.3)
            .lineLimit(1).truncationMode(.middle).frame(height: 20).help(row.details)
          if row.app.kind != .gemini {
            HStack(spacing: 3) {
              Text(row.who).allowsTightening(true).minimumScaleFactor(0.92).truncationMode(.middle)
              if let plan = row.plan { Text("· \(plan)").layoutPriority(1) }
            }
            .font(.system(size: 12)).foregroundStyle(colors.muted).lineLimit(1).frame(height: 18)
            .help(row.details + " · " + row.source)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if row.hasDesktopApp {
          ProfileSwitch(row: row, front: front) { actions.open(row) }
            .fixedSize()
            .padding(.leading, 10)
            .padding(.trailing, 4)
        } else {
          Text(tr("CLI only")).font(.system(size: 11.5, weight: .medium)).foregroundStyle(colors.muted).fixedSize()
        }
      }
      .frame(height: row.app.kind == .gemini ? 38 + readingHeight + (reserveTimestamp ? 20 : 0) : nil)
      if row.app.kind != .gemini {
        if row.account.usage.count > slots {
          ScrollView { readings }.frame(height: readingHeight).id(row.id)
        } else {
          readings.frame(height: readingHeight)
        }
        Group {
          if let stale = row.stale {
            Label(stale, systemImage: "clock").font(.system(size: 11.5)).foregroundStyle(colors.muted).padding(.top, 6)
          } else if reserveTimestamp {
            Color.clear.frame(height: 20)
          }
        }.frame(height: reserveTimestamp ? 20 : nil)
      }
    }.padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 11)
      .background {
        ZStack(alignment: .top) {
          Palette.card
          if limelight {
            GeometryReader { bounds in
              RadialGradient(
                colors: [Palette.highlight, .clear], center: UnitPoint(x: 0.9, y: 0), startRadius: 0,
                endRadius: min(218, bounds.size.height)
              )
              .scaleEffect(x: 1, y: 0.76, anchor: .top)
            }
          } else {
            RadialGradient(
              colors: [colors.green.opacity(0.10), .clear], center: UnitPoint(x: 0.8, y: 0), startRadius: 0,
              endRadius: 150)
          }
          SelectionLight(profileID: row.id)
          CardEdge().allowsHitTesting(false).accessibilityHidden(true)
        }.clipShape(RoundedRectangle(cornerRadius: 12))
      }.padding(.horizontal, 1)
      .foregroundStyle(colors.text)
      .tint(colors.green)
      .environment(\.surfaceColors, colors)
  }

}

struct RowView: View {
  @Environment(\.colorScheme) private var scheme
  let row: Row
  let icon: NSImage?
  let selected: Bool
  let front: Bool
  let favourite: Bool
  let actions: PanelActions
  let columns: UsageColumns
  var hovered = false
  var menuOpen = false
  @ViewState private var inside = false

  private func number(_ window: UsageWindow?, width: CGFloat) -> some View {
    Text(window.map { "\(Int($0.percent.rounded()))%" } ?? "")
      .monospacedDigit().foregroundStyle(Palette.warning(window?.percent ?? 0) ? Palette.red : Palette.text)
      .frame(width: width, alignment: .trailing)
      .help(window.map(usageHelp) ?? "")
  }
  var body: some View {
    HStack(spacing: 0) {
      Button {
        actions.preview(row)
      } label: {
        HStack(spacing: 7) {
          Group {
            if front {
              HStack(spacing: 2) {
                ForEach([6, 12, 8], id: \.self) { h in Capsule().frame(width: 2, height: CGFloat(h)) }
              }.foregroundStyle(Palette.green)
            } else {
              Image(systemName: row.running ? "circle.fill" : "circle").font(.system(size: 7)).foregroundStyle(
                Palette.muted)
            }
          }.frame(width: 14)
          if let icon { Image(nsImage: icon).resizable().frame(width: 30, height: 30).accessibilityHidden(true) }
          VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
              Text(row.heading(showLogos: icon != nil)).font(.system(size: 13, weight: .medium)).truncationMode(.middle)
              if favourite { Image(systemName: "pin.fill").font(.system(size: 10)).foregroundStyle(Palette.green) }
              if row.stale != nil { Image(systemName: "clock").font(.system(size: 10)) }
            }
            if row.app.kind != .gemini {
              HStack(spacing: 3) {
                Text(row.hasDesktopApp ? row.who : tr("CLI only")).truncationMode(.middle)
                if let plan = row.plan {
                  Text("· \(plan)").layoutPriority(1)
                }
              }.font(.system(size: 11.5)).foregroundStyle(Palette.muted)
            }
          }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.leading, 7).frame(height: 47).contentShape(Rectangle())
      }.buttonStyle(.plain).help(row.details)
        .accessibilityLabel([tr("Preview"), row.details, row.status(front: front)].joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
      let usage = row.account.overallUsage
      if !usage.isEmpty && columns.width > 0 {
        Button {
          actions.preview(row)
        } label: {
          HStack(spacing: 0) {
            if columns.short { number(usage.first { !$0.isWeek }, width: UsageColumns.shortWidth) }
            if columns.week { number(usage.first { $0.isWeek }, width: UsageColumns.weekWidth) }
          }.font(.system(size: 12)).frame(height: 40).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(tr("Preview") + " · " + row.heading(showLogos: false))
          .accessibilityValue(usage.map(usageHelp).joined(separator: ", "))
      }
      IconButton(symbol: "arrow.up.right", help: tr("Open") + " · " + row.heading(showLogos: false)) {
        actions.open(row)
      }
      .disabled(!row.hasDesktopApp).padding(.leading, 3)
      MoreButton(
        help: tr("More") + " · " + row.heading(showLogos: false), target: .profile(row.id), active: menuOpen,
        actions: actions)
    }.padding(.trailing, 2).frame(height: 47)
      .background {
        RoundedRectangle(cornerRadius: 9).fill(
          selected
            ? (scheme == .light ? Palette.selection : Palette.green.opacity(0.105))
            : inside || hovered ? Palette.lit : .clear
        )
        .animation(panelMoves ? .easeOut(duration: 0.18) : nil, value: inside)
        .animation(panelMoves ? .easeOut(duration: 0.28) : nil, value: selected)
        if selected {
          SelectionLight(profileID: row.id, compact: true)
            .transition(.opacity.animation(panelMoves ? .easeOut(duration: 0.22) : nil))
        }
      }
      .overlay(alignment: .leading) { if selected { Capsule().fill(Palette.green).frame(width: 2, height: 24) } }
      .contentShape(Rectangle()).onHover { inside = $0 }.contextMenu { menu }
  }
  private var menu: some View {
    let items = row.commands(favourite: favourite, actions: actions)
    return ForEach(items.indices, id: \.self) { i in
      let item = items[i]
      Button(item.title, systemImage: item.symbol, role: item.destructive ? .destructive : nil, action: item.run)
    }
  }
}

/// Both labels participate in layout, so pointing at the switch never moves the arrow or title.
struct ProfileSwitch: View {
  let row: Row
  let front: Bool
  let open: () -> Void
  @ViewState private var hovered = false
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduce

  var body: some View {
    let name = row.status(front: front)
    let action = tr(row.app.kind == .gemini || row.account.signedIn ? "Open" : "Sign in")
    let reveal = hovered || focused || (stillPanel && CommandLine.arguments.contains("--hover-switch"))
    let shift: CGFloat = panelMoves && !reduce ? 3 : 0
    Button(action: open) {
      HStack(spacing: 7) {
        ZStack {
          Group {
            if front {
              Crest(label: name)
            } else {
              HStack(spacing: 5) {
                Image(systemName: row.running ? "circle.fill" : "circle").font(.system(size: 7))
                Text(name)
              }
            }
          }.opacity(reveal ? 0 : 1).offset(y: reveal ? -shift : 0)
          Text(action).opacity(reveal ? 1 : 0).offset(y: reveal ? 0 : shift)
        }
        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
          .offset(x: reveal ? shift / 3 : 0, y: reveal ? -shift / 3 : 0)
      }
      .font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.switchInk)
      .padding(.horizontal, 11).frame(height: 30)
      .background(Palette.switchFill, in: RoundedRectangle(cornerRadius: 8))
      .contentShape(Rectangle())
      .animation(shift > 0 ? .easeInOut(duration: 0.16) : nil, value: reveal)
    }
    .buttonStyle(.plain)
    .focused($focused)
    .onHover { hovered = $0 }
    .accessibilityLabel(action + " · " + row.heading(showLogos: false))
    .accessibilityValue(name)
  }
}

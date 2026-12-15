// Checks from a terminal: what the app reads, and pictures of what it draws.

import AppKit
import SwiftUI

/// Says on standard error that a picture could not be written, and stops with a failure.
func failToWrite(_ path: String, _ error: Error) -> Never {
  FileHandle.standardError.write(Data("twinkle: could not write \(path): \(error.localizedDescription)\n".utf8))
  exit(1)
}

/// Runs `--list`, `--snapshot` or `--snapshot-label` if asked for: ways to check what the app
/// reads and draws from a terminal, since its panel cannot be opened from one.
func runDebugCommands() {
  // `--list` prints what the panel would show (without email addresses), for checking from a terminal.
  let sample = CommandLine.arguments.contains("--sample")
  if !sample, askCodex, CommandLine.arguments.contains("--list") || CommandLine.arguments.contains("--snapshot") {
    for home in codexHomes {
      if let windows = fetchCodexUsage(home: home) { liveCodexUsage[home] = (windows, Date()) }
    }
  }

  if CommandLine.arguments.contains("--list") {
    for row in loadSections().flatMap(\.rows) {
      let usage = row.account.usage.map { "\($0.id) \(Int($0.percent))%" }.joined(separator: ", ")
      print(
        "\(row.id): \(row.running ? "running" : "not running")",
        "email \(row.account.email == nil ? "missing" : "found")",
        "plan \(row.account.plan ?? "-")",
        "usage \(usage.isEmpty ? "-" : usage)", separator: " | ")
    }
    exit(0)
  }

  // `--snapshot <file.png> [--dark] [--demo] [--sample] [--front <n>] [--draft [name]] [--settings [--dropdown <id>]] [--delete] [--hover <n>]` renders the panel to an image, for checking its look without opening the menu.
  if let flag = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > flag + 1 {
    MainActor.assumeIsolated {
      let dark = !CommandLine.arguments.contains("--light") && (sample || CommandLine.arguments.contains("--dark"))
      if sample {
        showLogosOverride = CommandLine.arguments.contains("--logos")
        favouritesOverride = []
      }
      // --demo fakes a nearly used up account and a hovered row, to check states that are rare in real data.
      let demo = CommandLine.arguments.contains("--demo")
      var sections = sample ? sampleSections(at: demo ? Date() : sampleTime, includeLogos: showLogos) : loadSections()
      if demo { favouritesOverride = sections.last?.rows.last.map { [$0.id] } }
      if demo, let first = sections.first?.rows.first {
        var account = first.account
        account.usage = [
          UsageWindow(minutes: 300, percent: 88, resetsAt: Date().addingTimeInterval(18 * 60 + 30)),
          UsageWindow(minutes: 10080, percent: 63, resetsAt: Date().addingTimeInterval(3 * 86400)),
        ]
        let row = Row(
          id: first.id, app: first.app, profile: first.profile, account: account, running: first.running,
          hasDesktopApp: first.hasDesktopApp)
        sections[0] = PanelSection(
          id: sections[0].id, icon: sections[0].icon, rows: [row] + sections[0].rows.dropFirst())
      }
      // --delete asks whether to delete the last profile that is not the default one.
      var snapshotRemoval: Removal?
      // --draft [name] shows the new profile form, with that name typed.
      var snapshotDraft: ProfileDraft?
      if let at = CommandLine.arguments.firstIndex(of: "--draft") {
        snapshotDraft = sample ? ProfileDraft(apps: profileApps.map(\.name), sample: true) : ProfileDraft()
        if CommandLine.arguments.count > at + 1, !CommandLine.arguments[at + 1].hasPrefix("--") {
          snapshotDraft?.type(CommandLine.arguments[at + 1])
        }
      }
      // --front <n> shows the nth account as the one in front, counted from 1 as listed without
      // one; 0 shows none. Without it, --sample puts Claude Work there, or else the
      // first running account.
      var snapshotFront: String?
      let plain = listed(sections).map(\.row)
      if let at = CommandLine.arguments.firstIndex(of: "--front") {
        if CommandLine.arguments.count > at + 1, let number = Int(CommandLine.arguments[at + 1]),
          plain.indices.contains(number - 1)
        {
          snapshotFront = plain[number - 1].id
        }
      } else if sample {
        snapshotFront =
          (plain.first { $0.app.kind == .claude && !$0.profile.isDefault } ?? plain.first(where: \.running))?.id
      }
      if sample && CommandLine.arguments.contains("--cli") { snapshotFront = nil }
      if sample && CommandLine.arguments.contains("--refreshing") {
        snapshotFront = plain.first { $0.app.kind == .codex }?.id
      }
      if CommandLine.arguments.contains("--delete") {
        snapshotRemoval = listed(sections).map(\.row).last { !$0.profile.isDefault }.map { Removal($0, sample: sample) }
      }
      // --hover <n> puts the pointer on the nth row, counted from 1.
      var snapshotHover: String?
      if let at = CommandLine.arguments.firstIndex(of: "--hover"), CommandLine.arguments.count > at + 1,
        let number = Int(CommandLine.arguments[at + 1])
      {
        let rows = listed(sections).map(\.row)
        if rows.indices.contains(number - 1) { snapshotHover = rows[number - 1].id }
      }
      // --dropdown <theme|menubar|language> opens that setting's menu, with --settings.
      var snapshotDropdown: String?
      if let at = CommandLine.arguments.firstIndex(of: "--dropdown"), CommandLine.arguments.count > at + 1 {
        snapshotDropdown = CommandLine.arguments[at + 1]
      }
      if sample, let at = CommandLine.arguments.firstIndex(of: "--crest"), CommandLine.arguments.count > at + 1,
        let frame = Int(CommandLine.arguments[at + 1]), (0...160).contains(frame)
      {
        snapshotCrestTime = Double(frame) * 1.03 / 16
      }
      let menu: MenuTarget?
      if CommandLine.arguments.contains("--settings") {
        menu = snapshotDropdown.flatMap(SettingMenu.init(rawValue:)).map(MenuTarget.setting)
      } else {
        menu =
          snapshotDropdown == "more" ? snapshotHover.map(MenuTarget.profile) ?? (plain.count == 1 ? .header : nil) : nil
      }
      stillPanel = true  // a picture shows the panel at rest
      let renderer = ImageRenderer(
        content: PanelView(
          sections: sections, actions: PanelActions(), menuTarget: menu,
          menuIndex: snapshotDropdown == "more" ? 0 : nil,
          front: snapshotFront,
          selected: snapshotRemoval?.row.id ?? snapshotSelection(plain) ?? snapshotFront,
          hoveredRow: snapshotHover ?? (demo ? sections.last?.rows.first?.id : nil), draft: snapshotDraft,
          settings: !CommandLine.arguments.contains("--settings")
            ? nil
            : sample
              ? PanelSettings(
                conflict: CommandLine.arguments.contains("--conflict"), logos: showLogos, login: false, shortcut: false,
                askCodex: true, menuBar: .always, theme: .system, language: nil)
              : PanelSettings(),
          removal: snapshotRemoval,
          refreshing: CommandLine.arguments.contains("--refreshing"),
          failure: CommandLine.arguments.contains("--failure") ? tr("Check that the app is installed") : nil,
          now: sample && !demo ? sampleTime : Date()
        ).environment(\.colorScheme, dark ? .dark : .light)
          .padding(16).background(sample ? Color.clear : Color(white: dark ? 0.08 : 0.55)))
      renderer.scale = 2
      guard let image = renderer.nsImage, let tiff = image.tiffRepresentation,
        let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
      else { exit(1) }
      do {
        try png.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
      } catch {
        failToWrite(CommandLine.arguments[flag + 1], error)
      }
    }
    exit(0)
  }

  // `--snapshot-label <file.png> [--sample]` renders the menu bar item for every profile and its animation, to
  // check them. With --sample it draws a picture that can be published instead: the item idle and with made-up
  // profiles in front, as it looks on a light menu bar and on a dark one.
  if let flag = CommandLine.arguments.firstIndex(of: "--snapshot-label"), CommandLine.arguments.count > flag + 1 {
    if CommandLine.arguments.contains("--sample") {
      writeSampleLabel(to: CommandLine.arguments[flag + 1])
      exit(0)
    }
    // Every profile as shown, then the animation's frames for the last one.
    let shown = apps.filter { desktopApp(of: $0) != nil }.flatMap { profiles(of: $0) }
    var items = shown.map { menuBarFrame(profile: $0, progress: 1) }
    if let last = shown.last {
      items += stride(from: 0.0, through: 1.0, by: 0.125).map {
        menuBarFrame(profile: last, progress: $0)
      }
    }
    let rowHeight: CGFloat = 24
    let size = NSSize(width: 220, height: CGFloat(items.count) * rowHeight)
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 4, pixelsHigh: Int(size.height) * 4, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSColor(white: 0.9, alpha: 1).setFill()
    NSRect(origin: .zero, size: size).fill()
    for (index, item) in items.enumerated() {
      let y = CGFloat(items.count - 1 - index) * rowHeight + (rowHeight - item.size.height) / 2
      item.draw(in: NSRect(origin: NSPoint(x: 10, y: y), size: item.size))
    }
    NSGraphicsContext.restoreGraphicsState()
    do {
      guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
      try png.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
    } catch {
      failToWrite(CommandLine.arguments[flag + 1], error)
    }
    exit(0)
  }
}

/// Writes the menu bar item's publishable picture: two strips of menu bar, a light one and a dark
/// one, each with the item idle, then naming the default profile and a profile called
/// Work. Nothing in it comes from this Mac's profiles.
func writeSampleLabel(to path: String) {
  let made = [defaultProfile, "work"].map { Profile(name: $0, configDir: "", dataDir: "") }
  let items =
    [menuBarIcon()] + made.map { menuBarFrame(profile: $0, progress: 1) }
  let barHeight: CGFloat = 28
  let padding: CGFloat = 14
  let between: CGFloat = 26
  let gap: CGFloat = 8
  let width = 2 * padding + items.map(\.size.width).reduce(0, +) + between * CGFloat(items.count - 1)
  let size = NSSize(width: width, height: 2 * barHeight + gap)
  let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 4, pixelsHigh: Int(size.height) * 4, bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  // The light bar on top, the dark one under it; the items are templates, so each takes its bar's ink.
  let bars = [(NSColor(white: 0.93, alpha: 1), NSColor.black), (NSColor(white: 0.14, alpha: 1), NSColor.white)]
  for (index, bar) in bars.enumerated() {
    let frame = NSRect(x: 0, y: CGFloat(bars.count - 1 - index) * (barHeight + gap), width: width, height: barHeight)
    bar.0.setFill()
    NSBezierPath(roundedRect: frame, xRadius: 8, yRadius: 8).fill()
    var x = padding
    for item in items {
      let inked = NSImage(size: item.size, flipped: false) { rect in
        item.draw(in: rect)
        bar.1.set()
        rect.fill(using: .sourceAtop)
        return true
      }
      inked.draw(in: NSRect(origin: NSPoint(x: x, y: frame.midY - item.size.height / 2), size: item.size))
      x += item.size.width + between
    }
  }
  NSGraphicsContext.restoreGraphicsState()
  do {
    guard let png = bitmap.representation(using: .png, properties: [:]) else { exit(1) }
    try png.write(to: URL(fileURLWithPath: path))
  } catch {
    failToWrite(path, error)
  }
}

// A Wednesday morning in local time keeps all frames on the same clock, including across midnight.
private let sampleTime = Calendar(identifier: .gregorian).date(
  from: DateComponents(year: 2025, month: 12, day: 3, hour: 9, minute: 41))!

/// Fictional data only. Do not enumerate user profiles or launch a CLI for publication assets.
func sampleSections(at now: Date = Date(), includeLogos: Bool = false) -> [PanelSection] {
  let flags = CommandLine.arguments
  if flags.contains("--empty") { return [] }
  return apps.enumerated().compactMap { index, app in
    if index != 0 && flags.contains("--single") { return nil }
    let icon = includeLogos ? desktopApp(of: app).flatMap { cachedFlatIcon(forFile: $0.path) } : nil
    if app.kind == .gemini {
      guard !flags.contains("--cli"), let p = profiles(of: app, in: "~").first else { return nil }
      let row = Row(
        id: rowID(app, p), app: app, profile: p, account: Account(), running: flags.contains("--running"),
        hasDesktopApp: true)
      return PanelSection(id: app.name, icon: icon, rows: [row])
    }
    var names = [defaultProfile, "work"]
    if flags.contains("--single") { names = [defaultProfile] }
    if flags.contains("--many") { names += ["design", "research", "studio", "a-long-name-for-layout-testing"] }
    let rows = names.enumerated().map { n, name -> Row in
      let p = profile(named: name, of: app, in: "~")
      let work = n == 1
      var account = Account(email: work ? "alex@studio.example" : "alex@example.com")
      account.plan = index == 0 ? (work ? "Team" : "Pro") : (work ? "Business" : "Plus")
      let five = flags.contains("--unknown") ? nil : now.addingTimeInterval(9000)
      let week = flags.contains("--unknown") ? nil : now.addingTimeInterval(475200)
      account.usage = [
        UsageWindow(
          label: "5h", percent: index == 0 ? (work ? 42 : 8) : (work ? 92 : 18), resetsAt: five, length: 18000),
        UsageWindow(
          label: "Week", percent: index == 0 ? (work ? 27 : 23) : (work ? 12 : 61), resetsAt: week, length: 604800),
      ]
      if index == 0 && work {
        account.usage.append(UsageWindow(label: "Week", percent: 51, resetsAt: week, length: 604800, model: "Fable"))
      }
      if flags.contains("--renewed") {
        account.usage[0] = UsageWindow(
          label: "5h", percent: 3, resetsAt: now.addingTimeInterval(17700), length: 18000)
      }
      if flags.contains("--stale") { account.usageAsOf = Date().addingTimeInterval(-7200) }
      if flags.contains("--partial") {
        if work { account.usage = [] } else { account.usage.removeAll { $0.isWeek == (app.kind == .claude) } }
      }
      if flags.contains("--no-reading") || flags.contains("--refreshing") { account.usage = [] }
      if flags.contains("--signed-out") { account = Account() }
      let running =
        !flags.contains("--cli")
        && (flags.contains("--single") || flags.contains("--running") || (index == 0 ? work : !work))
      return Row(
        id: rowID(app, p), app: app, profile: p, account: account, running: running,
        hasDesktopApp: !flags.contains("--cli"))
    }
    return PanelSection(id: app.name, icon: icon, rows: rows)
  }
}

private func snapshotSelection(_ rows: [Row]) -> String? {
  let args = CommandLine.arguments
  guard let flag = args.firstIndex(of: "--select"), args.count > flag + 1, let n = Int(args[flag + 1]), n > 0,
    n <= rows.count
  else { return nil }
  return rows[n - 1].id
}

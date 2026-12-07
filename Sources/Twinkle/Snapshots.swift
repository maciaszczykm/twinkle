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
  if askCodex, CommandLine.arguments.contains("--list") || CommandLine.arguments.contains("--snapshot") {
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
      let dark = CommandLine.arguments.contains("--dark")
      // --demo fakes a nearly used up account and a hovered row, to check states that are rare in real data.
      let demo = CommandLine.arguments.contains("--demo")
      var sections = loadSections()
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
        snapshotDraft = ProfileDraft()
        if CommandLine.arguments.count > at + 1, !CommandLine.arguments[at + 1].hasPrefix("--") {
          snapshotDraft?.type(CommandLine.arguments[at + 1])
        }
      }
      // --sample swaps in made-up accounts and a profile called Work, for a picture that can be published.
      let sample = CommandLine.arguments.contains("--sample")
      // Nothing of this Mac's own settings goes into such a picture either: names unless --logos
      // asks for logos, no favourites, and the settings as they come.
      if sample {
        showLogosOverride = CommandLine.arguments.contains("--logos")
        if !demo { favouritesOverride = [] }
      }
      if sample {
        let hour: TimeInterval = 3600
        sections = sections.map { section in
          PanelSection(
            id: section.id, icon: section.icon,
            rows: section.rows.map { row in
              let personal = row.profile.isDefault
              var account = Account(email: personal ? "alex@example.com" : "alex@work.example.com")
              switch row.app.kind {
              case .claude:
                account.plan = personal ? "Pro" : "Team"
                let fiveHourReset = Date().addingTimeInterval(2.5 * hour)
                let weekReset = Date().addingTimeInterval(5.5 * 24 * hour)
                account.usage = [
                  UsageWindow(label: "5h", percent: personal ? 42 : 8, resetsAt: fiveHourReset, length: 5 * hour),
                  UsageWindow(label: "Week", percent: personal ? 27 : 23, resetsAt: weekReset, length: 7 * 24 * hour),
                ]
                if personal {
                  account.usage.append(
                    UsageWindow(label: "Week", percent: 51, resetsAt: weekReset, length: 7 * 24 * hour, model: "Fable"))
                }
              case .codex:
                account.plan = personal ? "Plus" : "Business"
                account.usage = [
                  UsageWindow(
                    minutes: 300, percent: personal ? 18 : 92, resetsAt: Date().addingTimeInterval(3.5 * hour)),
                  UsageWindow(
                    minutes: 10080, percent: personal ? 61 : 12, resetsAt: Date().addingTimeInterval(4.5 * 24 * hour)),
                ]
              }
              let profile =
                personal
                ? row.profile : Profile(name: "work", configDir: row.profile.configDir, dataDir: row.profile.dataDir)
              return Row(
                id: row.id, app: row.app, profile: profile, account: account,
                running: personal, hasDesktopApp: row.hasDesktopApp)
            })
        }
      }
      // --front <n> shows the nth account as the one in front, counted from 1 as listed without
      // one; 0 shows none. Without it, --sample puts Claude's default profile there, or else the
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
          (plain.first { $0.app.kind == .claude && $0.profile.isDefault } ?? plain.first(where: \.running))?.id
      }
      if CommandLine.arguments.contains("--delete") {
        snapshotRemoval = listed(sections).map(\.row).last { !$0.profile.isDefault }.map(Removal.init)
        // The made-up profile has no folders; show the ones it would have, not the real profile's.
        if sample, let row = snapshotRemoval?.row {
          let made = profile(named: row.profile.name, of: row.app)
          snapshotRemoval?.folders = [made.configDir, made.dataDir]
        }
      }
      // --hover <n> puts the pointer on the nth row, counted from 1, which shows its actions.
      var snapshotHover: String?
      if let at = CommandLine.arguments.firstIndex(of: "--hover"), CommandLine.arguments.count > at + 1,
        let number = Int(CommandLine.arguments[at + 1])
      {
        let rows = listed(sections, front: snapshotFront).map(\.row)
        if rows.indices.contains(number - 1) { snapshotHover = rows[number - 1].id }
      }
      // --dropdown <menubar|language> opens that setting's menu, with --settings.
      var snapshotDropdown: String?
      if let at = CommandLine.arguments.firstIndex(of: "--dropdown"), CommandLine.arguments.count > at + 1 {
        snapshotDropdown = CommandLine.arguments[at + 1]
      }
      stillPanel = true  // a picture shows the panel at rest
      let renderer = ImageRenderer(
        content: PanelView(
          sections: sections, actions: PanelActions(), front: snapshotFront,
          selected: snapshotRemoval?.row.id ?? (demo ? sections[0].rows.dropFirst().first?.id : nil),
          hoveredRow: snapshotHover ?? (demo ? sections.last?.rows.first?.id : nil), draft: snapshotDraft,
          settings: !CommandLine.arguments.contains("--settings")
            ? nil
            : sample
              ? PanelSettings(
                logos: showLogos, login: false, shortcut: false, askCodex: true, menuBar: .always, language: nil,
                dropdown: snapshotDropdown)
              : PanelSettings(dropdown: snapshotDropdown),
          removal: snapshotRemoval
        )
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
    let shown = apps.filter { desktopApp(of: $0) != nil }.flatMap { app in profiles(of: app).map { (app, $0) } }
    var items = shown.map { menuBarFrame(app: $0.0, profile: $0.1, progress: 1) }
    if let last = shown.last {
      items += stride(from: 0.0, through: 1.0, by: 0.125).map {
        menuBarFrame(app: last.0, profile: last.1, progress: $0)
      }
    }
    let rowHeight: CGFloat = 24
    let size = NSSize(width: 140, height: CGFloat(items.count) * rowHeight)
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
/// one, each with the item idle, then naming Claude's default profile and a Codex profile called
/// Work. Nothing in it comes from this Mac's profiles.
func writeSampleLabel(to path: String) {
  let made = [defaultProfile, "work"].map { Profile(name: $0, configDir: "", dataDir: "") }
  let items =
    [menuBarIcon()] + zip(apps, made).map { menuBarFrame(app: $0.0, profile: $0.1, progress: 1) }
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

// Account details and usage, read from the apps' local files.

import AppKit

// The numbers come from files, so they can be anything; some would crash what draws them.

/// A percentage kept to what can be shown. Above 100 is kept: a limit can be overrun.
private func bounded(percent: Double) -> Double { percent.isFinite ? min(max(percent, 0), 999) : 0 }

/// A reset time, unless it is further off than any limit's window could reach.
private func plausible(reset: Date?) -> Date? {
  reset.flatMap { $0.timeIntervalSinceNow < 366 * 86400 ? $0 : nil }
}

struct UsageWindow {
  let label: String
  let percent: Double
  let resetsAt: Date?  // nil when unknown
  let length: TimeInterval?  // how long the window lasts, when known
  private let hasReset: Bool
  /// The model a limit is for, when it holds back only that one.
  var model: String? = nil

  /// What tells an account's windows apart.
  var id: String { [label, model].compactMap { $0 }.joined(separator: " ") }

  /// For the tooltip: when the window resets, or that it has. Nil when unknown.
  var caption: String? {
    if let resetsAt { return (polish ? "Odnowienie: " : "Resets ") + dayAndTime.string(from: resetsAt) }
    return hasReset ? tr("Reset") : nil
  }

  /// A Codex rate limit window. One that has reset since it was read is empty again.
  init(minutes: Int, percent: Double, resetsAt: Date?) {
    let minutes = (0...366 * 24 * 60).contains(minutes) ? minutes : 0
    label = minutes == 300 ? "5h" : minutes == 10080 ? "Week" : "\(minutes / 60)h"
    length = minutes > 0 ? TimeInterval(minutes * 60) : nil
    // A missing reset date says nothing about whether the reported usage has reset.
    hasReset = resetsAt.map { $0 <= Date() } ?? false
    self.percent = hasReset ? 0 : bounded(percent: percent)
    self.resetsAt = hasReset ? nil : plausible(reset: resetsAt)
  }

  init(label: String, percent: Double, resetsAt: Date? = nil, length: TimeInterval? = nil, model: String? = nil) {
    self.label = label
    self.percent = bounded(percent: percent)
    self.model = model
    self.resetsAt = plausible(reset: resetsAt)
    self.length = length
    hasReset = false
  }

  var isWeek: Bool { label == "Week" }

  /// How much of the window has passed, from 0 to 1. Nil without a reset time or a length.
  func passed(at now: Date = Date()) -> Double? {
    guard let resetsAt, let length, length.isFinite, length > 0 else { return nil }
    return min(max(1 - resetsAt.timeIntervalSince(now) / length, 0), 1)
  }

  /// Whether more is used than time has passed: at this rate the limit is reached before the reset.
  func aheadOfPace(at now: Date = Date()) -> Bool? {
    passed(at: now).map { percent > $0 * 100 }
  }

  /// Time until the window resets, in its largest whole unit, one letter per unit; in Polish an
  /// hour is "g", for godzina. Nil when the reset time is not known.
  func timeLeft(at now: Date = Date()) -> String? {
    guard let resetsAt else { return nil }
    let minutes = max(Int(resetsAt.timeIntervalSince(now) / 60), 1)
    let hours = minutes / 60
    let days = hours / 24
    return minutes < 60 ? "\(minutes)m" : hours < 24 ? "\(hours)\(polish ? "g" : "h")" : "\(days)d"
  }

  /// The window's name written out, for the card of the account in front.
  var title: String {
    if isWeek { return [tr("Week"), model].compactMap { $0 }.joined(separator: " · ") }
    guard label.hasSuffix("h") else { return label }
    let hours = String(label.dropLast())
    return polish ? "\(hours) godz." : hours == "1" ? "1 hour" : "\(hours) hours"
  }

  /// When the window resets, for the card: "resets in 3h". Nil when not known.
  func resetNote(at now: Date = Date()) -> String? {
    if hasReset { return tr("reset") }
    return timeLeft(at: now).map { (polish ? "odnowienie za " : "resets in ") + $0 }
  }

  /// Usage against time, for the card: under or ahead of pace, and how much of the window is gone.
  func paceNote(at now: Date = Date()) -> String? {
    guard let passed = passed(at: now), let ahead = aheadOfPace(at: now) else { return nil }
    let percent = Int((passed * 100).rounded())
    if polish {
      return "\(ahead ? "Powyżej" : "Poniżej") tempa: minęło \(percent)% \(isWeek ? "tygodnia" : "okna")"
    }
    return "\(ahead ? "Ahead of" : "Under") pace: \(percent)% of the \(isWeek ? "week" : "window") has passed"
  }
}

struct Account {
  var email: String?
  var plan: String?
  var usage: [UsageWindow] = []
  var usageAsOf: Date?
  /// The desktop app is signed in, even if nothing says as whom. Its own files hold no readable
  /// email or plan; for Claude those come from Claude Code's sign-in.
  var desktopSignedIn = false

  var signedIn: Bool { email != nil || desktopSignedIn }

  /// The limits that hold back every model.
  var overallUsage: [UsageWindow] { usage.filter { $0.model == nil } }
}

func readJSON(_ path: String) -> [String: Any]? {
  guard let data = FileManager.default.contents(atPath: path) else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func words(_ identifier: String) -> String {
  identifier.replacingOccurrences(of: "_", with: " ").capitalized
}

/// One limit as one of Claude's two sources read it.
private struct Reading {
  let percent: Double
  let takenAt: Date
}

/// A time as Claude Code writes it, such as 2026-12-03T13:40:00.830976+00:00.
private func isoDate(_ value: Any?) -> Date? {
  guard let text = value as? String else { return nil }
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  if let date = formatter.date(from: text) { return date }
  formatter.formatOptions = [.withInternetDateTime]
  return formatter.date(from: text)
}

/// The newest of the readings that still say something about now. `reset` is the last reset time
/// known for the window: once it has passed, readings from before it are of a window that is
/// over. Without a newer one to go by, a reading is kept for as long as its window lasts.
private func current(_ readings: [Reading?], reset: Date?, length: TimeInterval) -> Reading? {
  let now = Date()
  return readings.compactMap { $0 }
    .filter { reading in
      guard now.timeIntervalSince(reading.takenAt) < length else { return false }
      return reset.map { $0 > now || reading.takenAt >= $0 } ?? true
    }
    .max { $0.takenAt < $1.takenAt }
}

/// The reading Claude Code cached in its account file, if it is of the account signed in there.
private func claudeCachedUsage(_ config: [String: Any]?) -> (
  utilization: [String: Any], takenAt: Date, organization: String?
)? {
  guard let cache = config?["cachedUsageUtilization"] as? [String: Any],
    let utilization = cache["utilization"] as? [String: Any], let time = cache["fetchedAtMs"] as? Double,
    let account = config?["oauthAccount"] as? [String: Any],
    cache["accountUuid"] as? String == account["accountUuid"] as? String
  else { return nil }
  return (utilization, Date(timeIntervalSince1970: time / 1000), account["organizationUuid"] as? String)
}

/// A profile's usage, from the last reading Claude Desktop saved and the one Claude Code cached
/// in `config`. The desktop app's has no reset times and Claude Code's has them, so each limit
/// takes the newer percentage and, while it is still to come, the cached reset time.
func claudeUsage(dataDir: String, config: [String: Any]? = nil) -> (windows: [UsageWindow], asOf: Date)? {
  let sample = (readJSON("\(dataDir)/plan-usage-history.json")?["samples"] as? [[String: Any]])?.last
  let saved = sample?["u"] as? [String: Any]
  let savedAt = (sample?["t"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }
  var cached = claudeCachedUsage(config)
  // The two apps can be signed in to different accounts; then the desktop app's reading stands alone.
  if let theirs = sample?["org"] as? String, let ours = cached?.organization, theirs != ours { cached = nil }

  var windows: [UsageWindow] = []
  var times: [Date] = []
  func add(_ label: String, length: TimeInterval, model: String? = nil, reset: Date?, _ readings: [Reading?]) {
    guard let reading = current(readings, reset: reset, length: length) else { return }
    windows.append(
      UsageWindow(
        label: label, percent: reading.percent, resetsAt: reset.flatMap { $0 > Date() ? $0 : nil },
        length: length, model: model))
    times.append(reading.takenAt)
  }

  for (label, savedKey, cachedKey, length) in [
    ("5h", "fh", "five_hour", 5.0 * 3600), ("Week", "sd", "seven_day", 7.0 * 86400),
  ] {
    let limit = cached?.utilization[cachedKey] as? [String: Any]
    let reset = isoDate(limit?["resets_at"])
    var fromDesktop: Reading?
    if let percent = saved?[savedKey] as? Double, let savedAt {
      fromDesktop = Reading(percent: percent, takenAt: savedAt)
    }
    var fromCache: Reading?
    if let percent = limit?["utilization"] as? Double, let cached {
      fromCache = Reading(percent: percent, takenAt: cached.takenAt)
    }
    add(label, length: length, reset: reset, [fromDesktop, fromCache])
  }

  // A model can have a weekly limit of its own; only the cached reading knows of those.
  for limit in cached?.utilization["limits"] as? [[String: Any]] ?? [] where limit["kind"] as? String == "weekly_scoped"
  {
    guard let model = ((limit["scope"] as? [String: Any])?["model"] as? [String: Any])?["display_name"] as? String,
      let percent = limit["percent"] as? Double, let cached
    else { continue }
    add(
      "Week", length: 7 * 86400, model: model, reset: isoDate(limit["resets_at"]),
      [Reading(percent: percent, takenAt: cached.takenAt)])
  }

  // As of the oldest reading shown, so that none is passed off as newer than it is.
  return times.min().map { (windows, $0) }
}

func claudeAccount(configFile: String, dataDir: String) -> Account {
  var result = Account()
  let config = readJSON(configFile)
  if let (windows, asOf) = claudeUsage(dataDir: dataDir, config: config) {
    result.usage = windows
    result.usageAsOf = asOf
  }
  // Only whether the desktop app holds a sign-in is looked at, never the sign-in itself.
  result.desktopSignedIn = readJSON("\(dataDir)/config.json")?["oauth:tokenCacheV2"] != nil
  guard let account = config?["oauthAccount"] as? [String: Any] else { return result }
  var plan = (account["organizationType"] as? String).map { words($0.replacingOccurrences(of: "claude_", with: "")) }
  // The record the desktop app writes, when Claude Code itself is not signed in, has no
  // organisation type. A team seat still names its plan: team_standard.
  if plan == nil, let seat = (account["seatTier"] as? String)?.split(separator: "_").first {
    plan = words(String(seat))
  }
  // The rate limit tier carries the Max multiplier, e.g. default_claude_max_5x. It goes after
  // whatever name was found, and stands alone when there is none.
  if let tier = account["organizationRateLimitTier"] as? String,
    let multiplier = tier.range(of: #"\d+x"#, options: .regularExpression)
  {
    plan = [plan, String(tier[multiplier])].compactMap { $0 }.joined(separator: " ")
  }
  result.email = account["emailAddress"] as? String
  result.plan = plan
  return result
}

/// Claims of a JWT, decoded locally without verifying it.
func jwtClaims(_ token: String) -> [String: Any]? {
  let parts = token.split(separator: ".")
  guard parts.count >= 2 else { return nil }
  var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
  payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
  guard let data = Data(base64Encoded: payload) else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

/// The newest session logs under a year/month/day tree, newest first.
func newestFiles(in directory: String, depth: Int, limit: Int) -> [String] {
  let names = ((try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []).sorted(by: >)
  if depth == 0 {
    return names.filter { $0.hasSuffix(".jsonl") }.prefix(limit).map { "\(directory)/\($0)" }
  }
  var result: [String] = []
  for name in names where result.count < limit {
    result += newestFiles(in: "\(directory)/\(name)", depth: depth - 1, limit: limit - result.count)
  }
  return result
}

func find(key: String, in value: Any) -> [String: Any]? {
  guard let dictionary = value as? [String: Any] else { return nil }
  if let match = dictionary[key] as? [String: Any] { return match }
  for child in dictionary.values {
    if let match = find(key: key, in: child) { return match }
  }
  return nil
}

/// The last rate limit snapshot Codex logged, with the time it was written.
func codexRateLimits(home: String) -> (limits: [String: Any], asOf: Date)? {
  for path in newestFiles(in: "\(home)/sessions", depth: 3, limit: 5) {
    guard let handle = FileHandle(forReadingAtPath: path) else { continue }
    defer { try? handle.close() }
    let size = (try? handle.seekToEnd()) ?? 0
    try? handle.seek(toOffset: size > 512_000 ? size - 512_000 : 0)
    let tail = String(decoding: (try? handle.readToEnd()) ?? Data(), as: UTF8.self)
    for line in tail.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
      guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)),
        let limits = find(key: "rate_limits", in: event)
      else { continue }
      let attributes = try? FileManager.default.attributesOfItem(atPath: path)
      return (limits, attributes?[.modificationDate] as? Date ?? Date())
    }
  }
  return nil
}

// Live Codex limits, asked from the user's own Codex install. Codex checks with OpenAI using
// that profile's login; this app never touches the login itself.

var liveCodexUsage: [String: (windows: [UsageWindow], asOf: Date)] = [:]  // by CODEX_HOME, main thread only

/// The Codex command line tool, looked up on each call so one installed while Twinkle runs is found.
func codexBinary() -> String? {
  apps.first { $0.kind == .codex }.flatMap(commandLineTool(of:))
}

/// What Twinkle tells `codex app-server`: who is asking, and for what.
func codexRequests(version: String) -> [String] {
  [
    #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"twinkle","title":"Twinkle","version":"\#(version)"}}}"#,
    #"{"method":"initialized"}"#,
    #"{"id":2,"method":"account/rateLimits/read"}"#,
  ]
}

/// Starts `codex app-server` for one profile, asks for its rate limits and stops it again.
func fetchCodexUsage(home: String, binary: String? = codexBinary()) -> [UsageWindow]? {
  guard let binary, FileManager.default.fileExists(atPath: "\(home)/auth.json") else { return nil }
  // A Codex that exits at once (too old for `app-server`, a broken install) leaves nobody to
  // read what is written to it; that write would end this app with SIGPIPE instead of failing.
  signal(SIGPIPE, SIG_IGN)
  let process = Process()
  process.executableURL = URL(fileURLWithPath: binary)
  process.arguments = ["app-server"]
  process.environment = ProcessInfo.processInfo.environment.merging(["CODEX_HOME": home]) { $1 }
  let input = Pipe()
  let output = Pipe()
  process.standardInput = input
  process.standardOutput = output
  process.standardError = FileHandle.nullDevice
  guard (try? process.run()) != nil else {
    for end in [input.fileHandleForReading, input.fileHandleForWriting] { try? end.close() }
    for end in [output.fileHandleForReading, output.fileHandleForWriting] { try? end.close() }
    return nil
  }
  // Whatever way this returns: stop Codex, collect it so it is no zombie, and close every pipe end.
  defer {
    if process.isRunning { process.terminate() }
    process.waitUntilExit()
    for end in [input.fileHandleForReading, input.fileHandleForWriting] { try? end.close() }
    for end in [output.fileHandleForReading, output.fileHandleForWriting] { try? end.close() }
  }
  DispatchQueue.global().asyncAfter(deadline: .now() + 15) { if process.isRunning { process.terminate() } }

  let requests = codexRequests(version: appVersion() ?? "unknown")
  guard (try? input.fileHandleForWriting.write(contentsOf: Data((requests.joined(separator: "\n") + "\n").utf8))) != nil
  else { return nil }

  // Replies are one JSON object per line; read until ours arrives or Codex exits.
  var buffer = Data()
  while true {
    let chunk = output.fileHandleForReading.availableData
    if chunk.isEmpty { return nil }
    buffer.append(chunk)
    while let newline = buffer.firstIndex(of: 0x0A) {
      let line = buffer[buffer.startIndex..<newline]
      buffer = buffer[buffer.index(after: newline)...]
      guard let reply = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
        reply["id"] as? Int == 2
      else { continue }
      guard let limits = (reply["result"] as? [String: Any])?["rateLimits"] as? [String: Any] else { return nil }
      return ["primary", "secondary"].compactMap { key in
        guard let window = limits[key] as? [String: Any], let percent = window["usedPercent"] as? Double else {
          return nil
        }
        return UsageWindow(
          minutes: window["windowDurationMins"] as? Int ?? 0, percent: percent,
          resetsAt: (window["resetsAt"] as? Double).map { Date(timeIntervalSince1970: $0) })
      }
    }
  }
}

var codexHomes: [String] {
  apps.filter { $0.kind == .codex }.flatMap(profiles(of:)).map(\.configDir)
}

func codexAccount(home: String) -> Account {
  var account = Account()
  if let tokens = readJSON("\(home)/auth.json")?["tokens"] as? [String: Any],
    let claims = (tokens["id_token"] as? String).flatMap(jwtClaims)
  {
    account.email = claims["email"] as? String
    let plan = (claims["https://api.openai.com/auth"] as? [String: Any])?["chatgpt_plan_type"] as? String
    account.plan = plan.map { $0.contains("business") ? "Business" : words($0) }
  }
  if let live = liveCodexUsage[home] {
    account.usage = live.windows
    account.usageAsOf = live.asOf
  } else if let (limits, asOf) = codexRateLimits(home: home) {
    for key in ["primary", "secondary"] {
      guard let window = limits[key] as? [String: Any], let percent = window["used_percent"] as? Double else {
        continue
      }
      account.usage.append(
        UsageWindow(
          minutes: window["window_minutes"] as? Int ?? 0, percent: percent,
          resetsAt: (window["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }))
    }
    account.usageAsOf = asOf
  }
  return account
}

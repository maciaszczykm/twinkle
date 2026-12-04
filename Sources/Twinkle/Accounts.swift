// Account details and usage, read from the apps' local files.

import AppKit

struct UsageWindow {
  let label: String
  let percent: Double
  let resetsAt: Date?  // nil when unknown
  private let hasReset: Bool

  /// For the tooltip: when the window resets, or that it has. Nil when unknown.
  var caption: String? {
    if let resetsAt { return (polish ? "Odnowienie: " : "Resets ") + dayAndTime.string(from: resetsAt) }
    return hasReset ? tr("Reset") : nil
  }

  /// A Codex rate limit window. One that has reset since it was read is empty again.
  init(minutes: Int, percent: Double, resetsAt: Date?) {
    label = minutes == 300 ? "5h" : minutes == 10080 ? "Week" : "\(minutes / 60)h"
    if let resetsAt, resetsAt > Date() {
      self.percent = percent
      self.resetsAt = resetsAt
      hasReset = false
    } else {
      self.percent = 0
      self.resetsAt = nil
      hasReset = true
    }
  }

  init(label: String, percent: Double) {
    self.label = label
    self.percent = percent
    resetsAt = nil
    hasReset = false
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
}

func readJSON(_ path: String) -> [String: Any]? {
  guard let data = FileManager.default.contents(atPath: path) else { return nil }
  return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
}

func words(_ identifier: String) -> String {
  identifier.replacingOccurrences(of: "_", with: " ").capitalized
}

/// The last usage reading Claude Desktop saved for a profile. It has no reset times, so a
/// reading older than its window is dropped instead of shown as current.
func claudeUsage(dataDir: String) -> (windows: [UsageWindow], asOf: Date)? {
  guard let samples = readJSON("\(dataDir)/plan-usage-history.json")?["samples"] as? [[String: Any]],
    let sample = samples.last, let usage = sample["u"] as? [String: Any], let time = sample["t"] as? Double
  else { return nil }
  let asOf = Date(timeIntervalSince1970: time / 1000)
  let age = Date().timeIntervalSince(asOf)
  var windows: [UsageWindow] = []
  if let fiveHour = usage["fh"] as? Double, age < 5 * 3600 {
    windows.append(UsageWindow(label: "5h", percent: fiveHour))
  }
  if let week = usage["sd"] as? Double, age < 7 * 86400 {
    windows.append(UsageWindow(label: "Week", percent: week))
  }
  return windows.isEmpty ? nil : (windows, asOf)
}

func claudeAccount(configFile: String, dataDir: String) -> Account {
  var result = Account()
  if let (windows, asOf) = claudeUsage(dataDir: dataDir) {
    result.usage = windows
    result.usageAsOf = asOf
  }
  // Only whether the desktop app holds a sign-in is looked at, never the sign-in itself.
  result.desktopSignedIn = readJSON("\(dataDir)/config.json")?["oauth:tokenCacheV2"] != nil
  guard let account = readJSON(configFile)?["oauthAccount"] as? [String: Any] else { return result }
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

  let requests = [
    #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"twinkle","title":"Twinkle","version":"1.0"}}}"#,
    #"{"method":"initialized"}"#,
    #"{"id":2,"method":"account/rateLimits/read"}"#,
  ]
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

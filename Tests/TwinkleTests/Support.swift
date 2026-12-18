import Foundation

/// Removing a defaults domain can leave an empty plist in the user's Library.
final class TestDefaults: UserDefaults {
  private var values: [String: Any] = [:]
  private var domains: [String: [String: Any]] = [:]

  override func object(forKey key: String) -> Any? { values[key] }
  override func set(_ value: Any?, forKey key: String) { values[key] = value }
  override func set(_ value: Bool, forKey key: String) { values[key] = value }
  override func removeObject(forKey key: String) { values[key] = nil }

  override func persistentDomain(forName name: String) -> [String: Any]? { domains[name] }
  override func setPersistentDomain(_ domain: [String: Any], forName name: String) { domains[name] = domain }
}

/// A folder of its own for one test, removed when the test lets go of it.
final class Scratch {
  let path: String

  init() {
    path = NSTemporaryDirectory() + "twinkle-tests-" + UUID().uuidString
    try! FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
  }

  deinit { try? FileManager.default.removeItem(atPath: path) }

  /// Writes `object` as JSON to `name` inside the folder, and returns the file's path.
  @discardableResult
  func write(_ object: Any, to name: String) -> String {
    let file = "\(path)/\(name)"
    try! JSONSerialization.data(withJSONObject: object).write(to: URL(fileURLWithPath: file))
    return file
  }
}

/// A token shaped like a JWT, carrying `claims`. It is signed by no one.
func token(_ claims: [String: Any]) -> String {
  let payload = try! JSONSerialization.data(withJSONObject: claims).base64EncodedString()
    .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    .replacingOccurrences(of: "=", with: "")
  return "header.\(payload).signature"
}

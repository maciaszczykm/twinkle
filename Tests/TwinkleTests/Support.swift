import Foundation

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

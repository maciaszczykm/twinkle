// Where the app's settings are kept, and bringing them over from before 1.1.

import Foundation

/// Twinkle's identifier until version 1.1, a placeholder. Settings were kept under it.
let formerIdentifier = "local.twinkle"

/// Copies the settings kept under the former identifier, once, so that favourites, the language
/// and the menu bar position survive the change. Settings made since are left as they are.
/// The `twinkle` command, run through its link, has no identifier of its own and is left alone.
func carryOverSettings(
  into defaults: UserDefaults = .standard, identifier: String? = Bundle.main.bundleIdentifier,
  from former: String = formerIdentifier
) {
  let doneKey = "SettingsCarriedOver"
  guard let identifier, identifier != former, !defaults.bool(forKey: doneKey) else { return }
  for (key, value) in defaults.persistentDomain(forName: former) ?? [:]
  where defaults.object(forKey: key) == nil {
    defaults.set(value, forKey: key)
  }
  defaults.set(true, forKey: doneKey)
}

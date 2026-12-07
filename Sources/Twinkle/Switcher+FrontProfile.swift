// The menu bar item names the profile of the Claude or Codex window in front.

import AppKit

extension Switcher {
  @objc func frontAppChanged() {
    showFrontProfile()
  }

  /// The profile whose Claude or Codex window is the front app, if one is.
  func frontProfile() -> (app: TargetApp, profile: Profile)? {
    guard let frontApp = NSWorkspace.shared.frontmostApplication,
      let app = apps.first(where: { $0.bundleID == frontApp.bundleIdentifier }),
      let profile = profiles(of: app).first(where: {
        runningInstance(of: app, profile: $0)?.processIdentifier == frontApp.processIdentifier
      })
    else { return nil }
    return (app, profile)
  }

  /// Unfolds the app's and the profile's name next to the icon while one of its windows is the
  /// front app, and folds it away otherwise or when the settings say not to name that profile.
  func showFrontProfile() {
    let active = frontProfile().flatMap { namedInMenuBar($0.profile) ? $0 : nil }
    // The last profile stays in `front` while it animates away.
    if let active { front = active }
    animateFront(to: active == nil ? 0 : 1)
  }

  /// Plays the menu bar item towards idle (0) or a shown profile (1), one frame per tick. The
  /// change is instant when Reduce Motion is on.
  func animateFront(to target: CGFloat) {
    frontAnimation?.invalidate()
    frontAnimation = nil
    let draw = { [weak self] in
      guard let self else { return }
      self.statusItem.button?.image = menuBarFrame(
        app: self.front?.app, profile: self.front?.profile, progress: self.frontProgress)
    }
    guard frontProgress != target, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      frontProgress = target
      return draw()
    }
    let duration = 0.45
    let rate = 1.0 / 60
    let timer = Timer(timeInterval: rate, repeats: true) { [weak self] timer in
      guard let self else { return timer.invalidate() }
      let step = CGFloat(rate / duration)
      self.frontProgress =
        target > self.frontProgress
        ? min(self.frontProgress + step, target) : max(self.frontProgress - step, target)
      draw()
      if self.frontProgress == target {
        timer.invalidate()
        self.frontAnimation = nil
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    frontAnimation = timer
  }
}

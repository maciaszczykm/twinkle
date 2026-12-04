// swift-tools-version: 5.9
import PackageDescription

// One executable: the menu bar app, which is also the `twinkle` command. `build.sh` wraps it
// into Twinkle.app; a package on its own does not make an app bundle.
let package = Package(
  name: "Twinkle",
  platforms: [.macOS(.v14)],
  targets: [
    .executableTarget(name: "Twinkle"),
    .testTarget(name: "TwinkleTests", dependencies: ["Twinkle"]),
  ]
)

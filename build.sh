#!/bin/zsh
# Build Twinkle.app into a folder: ./build.sh <folder>
# The Homebrew formula and the justfile's build recipe both call this. It touches nothing
# outside that folder and its own .build.
set -euo pipefail

if (( $# != 1 )); then
  echo "Usage: ./build.sh <folder>" >&2
  exit 1
fi

src=${0:A:h}
app=$1/Twinkle.app

# SwiftPM's own sandbox cannot start inside Homebrew's, and the package has nothing to keep in one:
# no dependencies and no build plugins.
swift build --package-path $src -c release --disable-sandbox

# The language folders are empty: the text is in Sources/Twinkle/Language.swift. They let macOS
# offer both languages for the app.
mkdir -p $app/Contents/MacOS $app/Contents/Resources/{en,pl}.lproj
cp $src/Info.plist $app/Contents/Info.plist
cp $src/AppIcon.icns $app/Contents/Resources/AppIcon.icns  # drawn by icon.swift
cp "$(swift build --package-path $src -c release --disable-sandbox --show-bin-path)/Twinkle" $app/Contents/MacOS/Twinkle
codesign --force --sign - $app

echo "Built $app"

#!/bin/zsh
# Build Twinkle.app.
#   ./build.sh           build into ~/Applications and link the `twinkle` command, for working on it
#   ./build.sh <folder>  build into <folder> and link nothing, as the Homebrew formula does
set -euo pipefail

src=${0:A:h}
app=${1:-~/Applications}/Twinkle.app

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

if (( $# == 0 )); then
  # The same binary is the command line tool. A copy installed with Homebrew owns that link.
  link=${HOMEBREW_PREFIX:-/opt/homebrew}/bin/twinkle
  if [[ -L $link && "$(readlink $link)" == *Cellar* ]]; then
    echo "Left $link alone: it belongs to the copy installed with Homebrew"
  else
    ln -sf $app/Contents/MacOS/Twinkle $link
  fi
fi

echo "Installed $app"

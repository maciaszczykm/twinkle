#!/bin/zsh
# Build Twinkle.app into a folder: ./build.sh <folder> [--universal]
# --universal builds for Apple silicon and Intel both, as a release is; without it, for this Mac.
# The justfile's build recipe and the Release workflow both call this. It touches nothing
# outside that folder and its own .build.
set -euo pipefail

if (( $# < 1 || $# > 2 )) || [[ ${2:---universal} != --universal ]]; then
  echo "Usage: ./build.sh <folder> [--universal]" >&2
  exit 1
fi

src=${0:A:h}
app=$1/Twinkle.app

# SwiftPM's own sandbox cannot start inside another one, and the package has nothing to keep in one:
# no dependencies and no build plugins.
flags=(--package-path $src -c release --disable-sandbox)
(( $# == 2 )) && flags+=(--arch arm64 --arch x86_64)
swift build $flags

# The language folders are empty: the text is in Sources/Twinkle/Language.swift. They let macOS
# offer both languages for the app.
mkdir -p $app/Contents/MacOS $app/Contents/Resources/{en,pl}.lproj
cp $src/Info.plist $app/Contents/Info.plist
cp $src/assets/AppIcon.icns $app/Contents/Resources/AppIcon.icns  # drawn by scripts/icon.swift
cp $src/LICENSE $app/Contents/Resources/LICENSE  # the license asks to go with every copy
# A running copy still maps its signed pages. Replace the inode instead of rewriting those pages.
staged=$(mktemp "$app/Contents/MacOS/.Twinkle.XXXXXXXX")
cp -p "$(swift build $flags --show-bin-path)/Twinkle" "$staged"
command mv -f "$staged" "$app/Contents/MacOS/Twinkle"
# The hardened runtime keeps other programs from loading their code into Twinkle.
codesign --force --options runtime --sign - $app

echo "Built $app"

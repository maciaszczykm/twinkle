#!/bin/zsh
# Build Twinkle and install it to ~/Applications
set -euo pipefail

src=${0:A:h}
app=~/Applications/Twinkle.app

# The language folders are empty: the text is in Sources/Language.swift. They let macOS offer both languages for the app.
mkdir -p $app/Contents/MacOS $app/Contents/Resources/{en,pl}.lproj
cp $src/Info.plist $app/Contents/Info.plist
cp $src/AppIcon.icns $app/Contents/Resources/AppIcon.icns  # drawn by icon.swift
swiftc -O -module-name Twinkle $src/Sources/*.swift -o $app/Contents/MacOS/Twinkle
codesign --force --sign - $app

# The same binary is the command line tool that zshrc asks for the profile commands.
ln -sf $app/Contents/MacOS/Twinkle ${HOMEBREW_PREFIX:-/opt/homebrew}/bin/twinkle

echo "Installed $app"

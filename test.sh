#!/bin/zsh
# Run Twinkle's tests
set -euo pipefail

src=${0:A:h}

# The tests use Swift Testing. With the Command Line Tools alone, its macros are not where the
# compiler looks, so point it at them; with Xcode they are found without help.
plugins=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
flags=()
if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools && -d $plugins ]]; then
  flags=(-Xswiftc -plugin-path -Xswiftc $plugins)
fi

swift test --package-path $src $flags "$@"

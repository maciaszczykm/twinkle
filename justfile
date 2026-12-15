# Twinkle's chores. Run `just` to list them.
#
# These work on a copy of the app built into .build/app, apart from an installed one.

app := justfile_directory() / ".build/app/Twinkle.app"
bin := app / "Contents/MacOS/Twinkle"

# List the recipes
default:
    @just --list --unsorted

# Build the app into .build/app
build:
    ./build.sh .build/app

# Build, then open this copy in place of whichever Twinkle is running
run: build
    -pkill -f "Twinkle.app/Contents/MacOS/Twinkle"
    sleep 1
    open "{{ app }}"

# Quit this copy and go back to the installed one, if there is one
stop:
    -pkill -f "{{ bin }}"
    -open /Applications/Twinkle.app

# Run the tests; arguments go to `swift test`, such as: just test --filter Language
test *args:
    #!/bin/zsh
    set -euo pipefail
    # The tests use Swift Testing. With the Command Line Tools alone, its macros are not where
    # the compiler looks, so point it at them; with Xcode they are found without help.
    plugins=/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
    flags=()
    if [[ "$(xcode-select -p)" == /Library/Developer/CommandLineTools && -d $plugins ]]; then
      flags=(-Xswiftc -plugin-path -Xswiftc $plugins)
    fi
    swift test $flags {{ args }}

# Rewrite the Swift code in the project's style (.swift-format)
format:
    swift format --in-place --recursive Sources Tests Package.swift scripts

# Check that the Swift code is in that style, changing nothing
lint:
    swift format lint --strict --recursive Sources Tests Package.swift scripts

# Check for security mistakes, with whichever scanners are installed; --strict wants them all
security *args:
    scripts/security.sh {{ args }}

# Print the accounts as the app reads them, without email addresses
list: build
    "{{ bin }}" --list

# Render the panel to a picture, such as: just snapshot /tmp/panel.png --sample --lang pl --settings
snapshot file *args: build
    "{{ bin }}" --snapshot "{{ file }}" {{ args }}

# Render the menu bar item for every profile, with its animation frames
snapshot-label file *args: build
    "{{ bin }}" --snapshot-label "{{ file }}" {{ args }}

# Redo the panel's picture: made-up accounts, in English, without logos
screenshot: build
    "{{ bin }}" --snapshot assets/screenshot.png --sample --lang en

# Preview Codex Default from Claude Work, then bring it to the front.
demo: build
    #!/bin/zsh
    set -euo pipefail
    frames=()
    snapshot() {
      local file=".build/demo-$1.png"
      shift
      "{{ bin }}" --snapshot "$file" --sample --lang en "$@"
      frames+=("$file")
    }
    snapshot start --front 4
    snapshot preview --front 4 --select 2
    snapshot open --front 4 --select 2 --hover-switch
    for frame in {0..24..2}; do
      snapshot "front-$frame" --front 2 --crest "$frame"
    done
    swift scripts/demo.swift assets/demo.png "${frames[@]}"

# Redo the README's picture of the menu bar item: made-up profiles, in English
menubar: build
    "{{ bin }}" --snapshot-label assets/menubar.png --sample --lang en

# Redo the picture GitHub shows for a shared link, from the screenshot and the icon
social:
    swift scripts/social.swift

# Print a version's release notes, its section of CHANGELOG.md; without one, what is unreleased
notes version="Unreleased":
    @./notes.sh "{{ version }}"

# Check that every tagged version has notes in CHANGELOG.md, and every GitHub release has some
check-notes:
    @./notes.sh --check

# Release a version, such as: just release 1.1.1. Sets it, dates its changelog section, tags it, pushes.
release version: lint test
    #!/bin/zsh
    set -euo pipefail
    [[ "{{ version }}" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "Give the version as 1.2.3"; exit 1 }
    [[ "$(git branch --show-current)" == main ]] || { echo "Release from main"; exit 1 }
    [[ -z "$(git status --porcelain)" ]] || { echo "Commit or stash your changes first"; exit 1 }
    git rev-parse -q --verify "refs/tags/v{{ version }}" >/dev/null && { echo "v{{ version }} exists already"; exit 1 }
    # The release's notes are what CHANGELOG.md lists under Unreleased.
    ./notes.sh Unreleased >/dev/null
    # And every earlier version still has its own.
    ./notes.sh --check

    # The version is the string on the line after its key.
    sed -i '' -e '/CFBundleShortVersionString/{' -e n -e 's|<string>.*</string>|<string>{{ version }}</string>|' -e '}' Info.plist
    awk -v heading="## {{ version }} — $(date +%F)" '{ print } /^## Unreleased$/ { print ""; print heading }' CHANGELOG.md > CHANGELOG.new
    command mv -f CHANGELOG.new CHANGELOG.md
    git commit -qam "Release {{ version }}"
    git tag -a "v{{ version }}" -m "Twinkle {{ version }}"
    git push origin main "v{{ version }}"
    echo "Released {{ version }}. The Release workflow now builds the download and points the cask at it."

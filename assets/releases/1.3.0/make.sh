#!/bin/bash
# Makes the pictures of version 1.3.0's release notes from the captures of the render tests:
#
#     TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder> xcodebuild … test \
#       -only-testing:ScrollioTests/PreferencesWindowRenderTests/testRenderReleasePictureOfTheSwitchingSpeed
#
# and once per language, into a folder `shots-<language>` inside that one, the guide's first step
# (docs/development.md, "Other languages"):
#
#     … -testPlan DebugInLanguage -testLanguage <language> -testRegion <region> test \
#       -only-testing:ScrollioTests/WelcomeGuideRenderTests/testRenderWelcome
#
# The ring is a capture of the open ring on macOS 26 (`ring-light-copy.png`, 440 points at 2x, on
# an empty page): a test cannot draw the system's glass. Then
#
#     assets/releases/1.3.0/make.sh <folder>
#
# The places are fixed: when a pane changes, look at the pictures.
set -euo pipefail
[ $# = 1 ] && [ -d "$1" ] || { echo "usage: assets/releases/1.3.0/make.sh <folder with the captures>" >&2; exit 2; }
SHOTS="$(cd "$1" && pwd)"
cd "$(dirname "$0")"
TOOL="$(mktemp -d)"
trap 'rm -rf "$TOOL"' EXIT
swiftc -O ../card.swift -o "$TOOL/card"
swiftc -O ../greetings.swift -o "$TOOL/greetings"
GREETINGS=()
for language in de fr es it pt-BR nl pl ru tr sl ja ko zh-Hans zh-Hant; do
    GREETINGS+=("$SHOTS/shots-$language/guide-1-welcome-mx-master-4-light.png")
done
"$TOOL/greetings" languages.png 160,630,880,160 "${GREETINGS[@]}"
"$TOOL/card" switching-speed.png "$SHOTS/release-gestures-light.png" 0,24,1040,336 0,1676,1040,204 --ring 48,1744,944,116
"$TOOL/card" shortcut-ring.png "$SHOTS/ring-light-copy.png" 0,176,880,528

#!/bin/bash
# Makes the pictures of version 1.2.3's release notes from the captures of the render tests:
#
#     TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder> xcodebuild … test \
#       -only-testing:ScrollioTests/PreferencesWindowRenderTests/testRenderReleasePictures \
#       -only-testing:ScrollioTests/PreferencesWindowRenderTests/testRenderSettingsImportSheet \
#       -only-testing:ScrollioTests/PreferencesWindowRenderTests/testRenderAnywhereVerticalAndMaster2S \
#       -only-testing:ScrollioTests/WelcomeGuideRenderTests/testRenderOptionsPlus
#     assets/releases/1.2.3/make.sh <folder>
#
# The places are fixed: when a pane changes, look at the pictures.
set -euo pipefail
[ $# = 1 ] && [ -d "$1" ] || { echo "usage: assets/releases/1.2.3/make.sh <folder with release-*.png>" >&2; exit 2; }
SHOTS="$(cd "$1" && pwd)"
cd "$(dirname "$0")"
TOOL="$(mktemp -d)"
trap 'rm -rf "$TOOL"' EXIT
swiftc -O ../card.swift -o "$TOOL/card"
card() { "$TOOL/card" "$1.png" "$SHOTS/$2-light.png" "${@:3}"; }
card zoom release-scrolling 0,1470,1040,580 --ring 48,1826,944,100
card own-gestures release-own-gestures 0,24,1000,72 0,560,1000,440
card smart-zoom release-buttons 0,24,1040,560 --ring 48,378,944,60 --open
card logi-options settings-import-options-plus 0,20,960,110 0,736,960,450
card welcome-guide guide-3-options-plus-mouse 0,60,1200,930 --ring 158,826,884,140
card high-resolution-wheel release-mouse 0,750,1040,580 --ring 48,1184,944,122
card reverse-screen-zoom release-scrolling 0,2050,1040,572 --ring 48,2480,944,122
card mx-master-2s pane-buttons-mx2s-forward 0,24,1040,900

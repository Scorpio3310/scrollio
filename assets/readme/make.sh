#!/bin/bash
# Makes the README's pictures from the windows the render tests photograph.
#
#     assets/readme/make.sh <folder>
#
# <folder> holds readme-<pane>-<light|dark>.png, written by
# PreferencesWindowRenderTests.testRenderReadmePictures and
# WelcomeGuideRenderTests.testRenderReadmePicture (the first says how to run both).
# frame.swift puts a whole window on the violet backdrop (<pane>-<appearance>.png),
# tile.swift cuts a part of one for the table under "Why Scrollio"
# (tile-<pane>-<appearance>.png). A part is X,Y,W,H in pixels from the window's top left
# corner, 16:10: when a pane changes, look at the tile, it may cut through a line of text.
set -euo pipefail
[ $# = 1 ] && [ -d "$1" ] || { echo "usage: assets/readme/make.sh <folder with readme-*.png>" >&2; exit 2; }
SHOTS="$(cd "$1" && pwd)"
cd "$(dirname "$0")"
TOOLS="$(mktemp -d)"
trap 'rm -rf "$TOOLS"' EXIT
swiftc -O frame.swift -o "$TOOLS/frame"
swiftc -O tile.swift -o "$TOOLS/tile"

appearance() {
    local mode="$1"; shift
    local pane
    for pane in scrolling buttons ring-edit app mouse; do
        "$TOOLS/frame" "$SHOTS/readme-$pane-$mode.png" "$pane-$mode.png" "$@"
    done
    "$TOOLS/frame" "$SHOTS/readme-welcome-guide-$mode.png" "welcome-guide-$mode.png" --size 2000x1560 "$@"
    tile() { "$TOOLS/tile" "$SHOTS/readme-$1-$mode.png" "$2" "tile-$1-$mode.png" "${@:3}"; }
    tile buttons 400,446,1040,650 "$@"
    tile gestures 400,118,1040,650 "$@"
    tile ring 400,264,1040,650 "$@"
    tile app 404,0,1000,625 "$@"
    tile thumb-wheel 424,1089,992,620 "$@"
    tile mouse 420,8,1000,625 "$@"
}
appearance light & LIGHT=$!
appearance dark --dark & DARK=$!
wait $LIGHT; wait $DARK

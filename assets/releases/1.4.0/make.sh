#!/bin/bash
# Makes the pictures of version 1.4.0's release notes from the captures of the render tests
# (`PreferencesWindowRenderTests`, the ring's pane with names, and `WelcomeGuideRenderTests`,
# the step for Logi Options+ with rings), in English and light:
#
#     assets/releases/1.4.0/make.sh <folder with the captures>
#
# The places are fixed: when a pane changes, look at the pictures.
set -euo pipefail
[ $# = 1 ] && [ -d "$1" ] || { echo "usage: assets/releases/1.4.0/make.sh <folder with the captures>" >&2; exit 2; }
SHOTS="$(cd "$1" && pwd)"
cd "$(dirname "$0")"
TOOL="$(mktemp -d)"
trap 'rm -rf "$TOOL"' EXIT
swiftc -O ../card.swift -o "$TOOL/card"
"$TOOL/card" ring.png "$SHOTS/ring-pane-named-light.png" 0,184,1040,708
"$TOOL/card" logi-options.png "$SHOTS/guide-3-options-plus-rings-light.png" 0,64,1200,780

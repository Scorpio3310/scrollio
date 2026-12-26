#!/bin/bash
# Makes the pictures of the release notes from 1.0.5 to 1.2.2. They were added afterwards:
# each version's own render tests drew its windows, from its tag, into one folder per version:
#
#     git worktree add <checkout> v1.2.0, and there
#     TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder>/1.2.0 xcodebuild … test (its render tests)
#     assets/releases/earlier.sh <folder>
#
# 1.2.0/button-menu-light.png is a capture of that version's menu, on macOS 27.3.
set -euo pipefail
[ $# = 1 ] && [ -d "$1" ] || { echo "usage: assets/releases/earlier.sh <folder with one folder per version>" >&2; exit 2; }
SHOTS="$(cd "$1" && pwd)"
cd "$(dirname "$0")"
TOOL="$(mktemp -d)"
trap 'rm -rf "$TOOL"' EXIT
swiftc -O card.swift -o "$TOOL/card"
card() { mkdir -p "$1"; "$TOOL/card" "$1/$2.png" "$SHOTS/$1/$3-light.png" "${@:4}"; }
card 1.0.5 shortcut-ring ring-pane 0,24,1038,850
card 1.0.5 ring-shortcuts ring-pane 0,880,1038,720
card 1.1.0 app-buttons app-page-buttons 0,24,1040,660
card 1.1.0 app-ring app-page-ring-own 0,24,1040,915
card 1.1.0 named-shortcuts buttons-pane-named 0,700,1040,760
card 1.1.1 no-display-frames guide-2-access-no-display-frames 0,60,1200,900 --ring 158,830,884,112
card 1.1.1 cannot-send-events guide-2-access-cannot-post-events 0,60,1200,960 --ring 158,830,884,166
card 1.1.2 follow-the-hand gestures-follow-mx-master-4 0,24,1040,1260 --ring 48,655,944,118
card 1.1.3 opposite-directions gestures-follow-mx-master-4 0,800,1040,460 --ring 48,888,944,150
card 1.1.4 protection-override guide-2-access-override-todo 0,60,1200,1050 --ring 158,895,884,140
card 1.1.4 not-for-all-apps guide-2-access-override-some-apps 0,60,1200,1070 --ring 158,895,884,166
card 1.2.0 button-menu button-menu 384,430,664,982 --ring 394,1282,390,120
card 1.2.0 precise-pointer mouse-mx-master-4-managed 0,1620,1040,550 --ring 48,1978,944,156
card 1.2.0 reverse-sideways scrolling-closed 0,360,1040,650 --ring 48,862,944,110
card 1.2.0 other-logitech-app other-logitech-apps/mouse-one 0,24,1040,560 --ring 40,346,960,82
card 1.2.1 apps apps-with-apps 0,24,1040,640
card 1.2.2 trackpad-style scrolling-advanced 0,1960,1040,440 --ring 48,2244,944,124

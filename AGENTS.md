# AGENTS.md

The single guidance file for coding agents (and people) working in this repository.
Tool-specific entry files (`CLAUDE.md`) only point here; do not keep a second copy of
these rules anywhere.

## Priority

1. The user's current request and the system or tool safety rules.
2. This file.
3. `.agents/docs/code-map.md`.
4. The current sources, the Xcode project and the test plans.

## Before you start

1. Read this file, then only the sources, tests and docs the task needs.
2. Run `git status --short` and keep changes that are already there.

## The project

- Scrollio is a macOS menu-bar app: Swift 5, AppKit, an Xcode project, two Swift packages
  (DGCharts and Sparkle). It is a non-commercial fork of Mos by Caldis (CC BY-NC 4.0). The attribution
  stays wherever it is: the notices at the top of `LICENSE`, "Licence and credits" in
  `README.md`, `NSHumanReadableCopyright` in `Scrollio/Info.plist`, the credit line in
  General, the file headers. `Scrollio/Acknowledgements.txt` ships inside the app and on
  the disk image and carries the same list of projects as the README: change both
  (`ReleaseReadinessTests` compares them).
- DGCharts is for the debug build only: it draws the Scroll Monitor
  (`Scrollio/Windows/MonitorWindow/`, every file inside `#if DEBUG`). The Release
  configuration of the app target leaves the package out of the link and of the bundle
  (`EXCLUDED_SOURCE_FILE_NAMES = DGCharts*`), so an `import DGCharts` outside `#if DEBUG`
  does not link in Release, and `scripts/release.sh` refuses an app that contains it.
- Names: the products are `Scrollio.app` (`com.nikklemenc.Scrollio`) and
  `Scrollio Debug.app` (`com.nikklemenc.Scrollio.debug`); the tests are
  `com.nikklemenc.ScrollioTests`. The project, folders and targets carry the same name:
  `Scrollio.xcodeproj`, `Scrollio/`, `ScrollioTests/`, targets `Scrollio` and
  `ScrollioTests`; the Swift modules are `Scrollio` (Release), `Scrollio_Debug` (Debug,
  what tests import) and `ScrollioTests`.
- "Mos" is the original app, never this one. The word stays only where it means that app
  or its authors: the credit and the licence, the header blocks at the top of the source
  files, comments in Chinese (the original authors'), and `LegacyAppQuitter`, which asks
  a running Mos to quit (`com.caldis.Mos`). Do not use it for anything of Scrollio's.
- Never rename persisted identifiers: UserDefaults keys, action identifiers (`scrollDash`,
  `scrollToggle` and `scrollBlock` among them), shortcut identifiers, JSON keys (such as
  `managedByScrollio`), Logi cache keys, CID and feature constants, storyboard object
  ids, string catalog keys. A settings file a user exported (`SettingsFile`) holds the
  same names, the UserDefaults keys and the JSON keys under them, and six names of its
  own: the rule covers the file too. The stored names that carried the original app's name were
  renamed once, together with the project and before the first public release, on the
  owner's decision and without a migration: the old names are not read. That is not a
  precedent.
- Deployment target: macOS 14.0 for every target. Do not write fallbacks for older
  systems. Gate only APIs newer than 14.0 (the existing `macOS 26` checks stay).
- A released copy updates itself with Sparkle (`Scrollio/Update/UpdateCenter.swift`, the
  only file that imports it; `UpdateCenterTests` holds that line). Only
  `scripts/release.sh` gives a build its update feed (`SUFeedURL`, through the build
  setting `SCROLLIO_UPDATE_FEED`): every other build starts no updater and makes no
  network request, and must stay that way (a development build is signed differently, so
  an update would cost the Accessibility permission). The feed is the file `appcast.xml`
  of the newest GitHub release; an update is accepted for its EdDSA signature
  (`SUPublicEDKey` in `Info.plist`, the update key's public half), checked before the
  image is opened. Do not change `SUPublicEDKey`, the feed address or the Sparkle
  settings in `Info.plist` without the owner: installed copies depend on them. The
  update key's private half is in the owner's keychain and nowhere in the repository:
  never run `scripts/update-key.sh create`, `export` or `import`, and never run Sparkle's
  `sign_update` or `generate_keys` against the keychain (macOS then asks the owner for
  the key). `CHANGELOG.md` has one part per released version; the update window and the
  release notes show it, with its pictures: `assets/releases/<version>/`, named under the
  point they belong to (`notes_html` in `scripts/release-lib.sh` says what a part may be
  written with; the window shows it as a web page, since Sparkle's Markdown draws none).
  What is merged between releases goes under `## Unreleased` above them, which becomes the next version's part. A part is written for the people
  who use the app, in the form of 1.0.5's: one bold line that sums it up, then `### New`
  and `### Fixed` (no `### Changed`: a step between two unreleased states is no news),
  short bullets, about 25 at most, in the interface's words (below: no "pane", "part" or
  "in front"). `ReleaseReadinessTests` reads the newest part for the headings and words.
- A release is made by hand with `scripts/release.sh` (see Commands)
  and published by the owner, from a commit that carries the tag `v<version>` (`v1.0.0`);
  the version of a release is its tag's. Never create, move, delete or push a tag unless
  the owner asked for exactly that, and never `git push --tags`: a clone can also hold
  the original project's tags (`1.0`, `1.0.0` … without a `v`), which must not reach
  Scrollio's repository. The original project (<https://github.com/Caldis/Mos>) is a
  separate repository: never push to it, and never open issues or pull requests there
  about Scrollio.
- Homebrew: the cask is in the owner's tap (`Scorpio3310/homebrew-tap`,
  `Casks/scrollio.rb`). `write_cask` in `scripts/release-lib.sh` is its one source, every
  release writes it, and the owner puts it there: never push to the tap. What a released
  app writes to `~/Library` is in two lists, the cask's `zap` and
  `docs/troubleshooting.md`, "Uninstall": change both (`ReleaseReadinessTests` compares
  them).
- Commit messages, tags, pull requests and release notes name no coding agent: no
  `Co-Authored-By: Claude`, no "Generated with" line, whatever a tool adds by itself
  (GitHub lists a co-author as a contributor). The original project's commits stay as they
  are.

## Commands

```bash
xcodebuild -scheme Debug -configuration Debug -destination 'platform=macOS' build
xcodebuild -scheme Debug -destination 'platform=macOS' test
xcodebuild -scheme Debug -destination 'platform=macOS' test -only-testing:ScrollioTests/<TestClassName>
xcodebuild -scheme Debug -destination 'platform=macOS' test -only-testing:ScrollioTests/<TestClassName>/<testMethodName>
xcodebuild -scheme Debug -destination 'platform=macOS' test -only-testing:ScrollioTests/ClosedWindowTests SWIFT_OPTIMIZATION_LEVEL=-O SWIFT_COMPILATION_MODE=wholemodule
xcodebuild -scheme Debug -configuration Release -destination 'platform=macOS' build
scripts/qa/lint-logi-boundary.sh
scripts/install.sh --check     # release build + signature, entitlement and binary checks
scripts/install.sh             # the same, then install to /Applications and start it
scripts/release.sh --check     # universal build signed with Developer ID + checks; nothing is notarized
scripts/release.sh             # the same, then notarized by Apple, packed into build/release/Scrollio-<version>.dmg and signed as an update (appcast.xml)
scripts/update-key.sh          # shows whether the update key in the keychain is the app's (the owner's to run)
```

- Always use the shared scheme `Debug`. Never build with `-target Scrollio`.
- `-only-testing:ScrollioTests/<name>` takes a test class, not a file. A name that is no
  class runs nothing and still ends "TEST SUCCEEDED", and many test files hold classes
  under other names (`MousePreferencesTests.swift`, `PreferencesWindowTests.swift`,
  `SettingsFileTests.swift`, `OptionsPlusTests.swift`, `ShortcutRingTests.swift` among them:
  `grep -h "^final class" ScrollioTests/<file>` lists a file's classes). After a narrow
  run, see in its output that the suites you meant ran (`Test Suite '<Class>' passed`).
  A test class this file names is one: `ReleaseReadinessTests` checks it.
- The tests run unoptimized, a release does not: the code of 1.2.3 kept every row of
  Buttons that was ever shown, but only built as a release (`ButtonBindingRow.init`).
  `ClosedWindowTests` (a closed window goes, with its panes and their rows) sees such a
  leak when it is built as above, optimized like a release. Run it so before a release and
  after a change to what a pane is made of; the other tests are not meant for it.
- `scripts/release.sh` builds the app for other people's Macs. It passes the Developer ID
  identity to that one build and leaves the project's signing settings alone. Without
  `--check` it uploads the build to Apple's notary service: run it only when the owner
  asked for a release. It never installs: its signature is not the development signature
  of the copy in `/Applications`, so that copy would be asked for Accessibility again.
  What it checks and what it leaves behind: `docs/development.md`, "Making a release". A check in
  either script never pipes a tool into `grep -q` (under `pipefail` a match then reads as
  no match): the output goes to a variable or a file first. The parts that can be tried
  without the Developer ID (signing Sparkle's helper programs, looking at every program's
  signature, writing the appcast and the Homebrew cask) are functions in
  `scripts/release-lib.sh`: try a change there on a copy of a built app with the "Apple
  Development" certificate, never by running `release.sh`.
- Install the release app with `scripts/install.sh`, not by copying a build by hand: it
  refuses a build whose signature differs from the installed app's (see the next point),
  one that carries `get-task-allow`, and one instrumented for code coverage (the test
  plans keep `codeCoverage` off for that reason).
- **Never pass `CODE_SIGNING_ALLOWED=NO`.** It re-signs `Scrollio Debug.app` ad hoc.
  The changed signature makes macOS ask for the Accessibility permission again, and if an
  instance with its global event tap is running, that modal prompt blocks the main thread
  and freezes all mouse and keyboard input. If it ever happened, rebuild normally to
  restore the signature.
- Keep the signing team and identities in the project as they are. Another Mac's team
  goes into `Local.xcconfig` (ignored by git; template `Local.xcconfig.example`), which
  `scripts/install.sh` passes to its build and a plain build takes with
  `-xcconfig Local.xcconfig` (`docs/development.md`, "Build from source").
- To check that code compiles, prefer a plain `build`: it starts nothing and changes no
  signature.
- Before `test`, make sure no debug instance runs: `pgrep -fl "Scrollio Debug.app"` must
  print nothing. The tests run inside that app with its startup side effects off
  (`AppRuntime`): the app's event taps and Logitech sessions are not started, the real
  settings are not written and no login item is registered.
- The suite passes with no display awake (a night run, a headless Mac): a test that needs
  a display link skips and says so. Each test has 60 seconds (the test plans' time limit),
  and the order is shuffled at every run: a test must not lean on the one before it.
- Render tests draw panes and the Welcome Guide to PNG files and run only when asked to:
  `TEST_RUNNER_SCROLLIO_SHOTS_DIR=<folder> xcodebuild … test -only-testing:ScrollioTests/<Class>`.
  xcodebuild hands a variable to the tests only when its name begins with `TEST_RUNNER_`
  (the tests see it without the prefix); a variable set in the shell without it does not
  arrive.

## Files and targets

- `Scrollio/` is a file-system-synchronized group: a file placed there is compiled, or
  copied into the app bundle, without a project edit. Put nothing there that should not
  ship. (`Scrollio/Acknowledgements.txt` is there because it should.)
- `ScrollioTests/` is **not** synchronized: a new test file must be added to
  `Scrollio.xcodeproj/project.pbxproj` (file reference, group entry, build file, Sources
  phase of the `ScrollioTests` target). A file that is only created is not compiled.
- After adding, moving or deleting Swift files, build or run the related tests.
- Outside the targets: `scripts/` (`install.sh`, `release.sh` with `release-lib.sh`,
  `update-key.sh`, `dmg/` with the disk image's picture and window layout, and the
  boundary lint, `localize.py`), `CHANGELOG.md`,
  `tools/` (hand-run HID++ probes and a toast harness; read `tools/README.md` before
  running a probe), `assets/readme/` (the README's pictures: the render tests photograph
  the windows, `make.sh` there frames and cuts them),
  and the documents a visitor reads first: `README.md` (kept short: what Scrollio is, how
  to get it, licence and credits) with the details it links to in `docs/`, `LICENSE`, `SECURITY.md`,
  `CONTRIBUTING.md`. They describe the app as it is: a change that makes one of their
  sentences untrue changes the sentence too.

## Module boundaries

See `.agents/docs/code-map.md` for the map. The rules:

- Logitech details (HID++ packets, device sessions, divert) stay inside `Scrollio/Logi/`.
  The rest of the app talks to `LogiCenter` and `Scrollio/Integration/` only.
  `scripts/qa/lint-logi-boundary.sh` enforces the allowlists and is run by
  `LogiBoundaryEnforcementTests`; run it after any change in `Scrollio/Logi/` or
  `Scrollio/Integration/`. It knows a Logitech type by its `Logi` prefix: give a new
  top-level type in `Scrollio/Logi/` that prefix, or add its name to `LOGI_SYMBOL` in the
  lint. `Scrollio/Logi/OptionsPlus/` reads Logi Options+'s settings, from a copy, never the
  original.
- Sparkle stays inside `Scrollio/Update/`: `UpdateCenter` is the only file that imports
  it, and the rest of the app sees `UpdateStatus` and its calls. Nothing else in the app
  makes a network request. Sparkle's delegate methods are optional, so one written under
  a slightly different name compiles and is never called: `UpdateCenterTests` lists the
  names Sparkle calls, add a new one there.
- Never open an alert that is modal for the app from a dispatch block. A run loop that
  starts inside a block of the main dispatch queue does not serve that queue, so while
  such an alert is open macOS runs no other block of it: button actions, gesture
  follow-ups, the thumb wheel and the Logitech answers would all wait for a click.
  Sparkle's standard windows do exactly that with "You're up to date!", "Update Error!"
  and "Update Installed" (`NSAlert.runModal`, called by the updater from the main
  queue). `UpdateWindows` (in `UpdateCenter.swift`) stands between the updater and
  Sparkle's windows, hands these three on from the main run loop itself
  (`UpdateWindows.fromTheRunLoop`: a timer in the common modes; the alert is the same,
  and the queue, the timers and the event taps go on behind it) and passes everything
  else on: keep the updater on it (never `SPUStandardUpdaterController`, never
  Sparkle's windows directly). Treat every new modal alert in the app the same way:
  `runModal` from a main-queue block is the trap, from a click, a timer or
  `fromTheRunLoop` it is not. Do not use `CFRunLoopPerformBlock` or
  `RunLoop.perform(inModes:)` for it: a block that stays holds back the other blocks of
  its turn. What can wait for the user without being modal for the app is a sheet on its
  window: the save and open panels and the import sheet of General › Settings file are
  sheets (`beginSheetModal`, `presentAsSheet`), each opened from the click or from the
  end of the sheet before it.
- A window or an alert opens while Scrollio is a menu bar app; the Dock icon
  (`Utils.showDockIcon`) comes afterwards, never right before. A menu bar app that
  becomes a Dock app and then opens a window gets it on the desktop Space of the
  display: for someone in a full-screen app it is not on screen at all, and may hold the
  keyboard all the same. Opened first, it is on the Space in use, over the full-screen
  app, and stays there when the icon comes (`WindowManager.showWindow` does it so for
  the settings). For updates `UpdateCenter` keeps the order: the window of a check the
  user asked for opens without the icon, which comes when the update starts to wait
  (Scrollio left the front with it unanswered); a scheduled find gets the icon and a
  badge and no window (Sparkle is told not to open one), and the window opens when the
  user comes to Scrollio or asks in the menu; before a window or an alert opens for
  someone who is elsewhere (the menu item, "Install Update", "Update Error!") the icon
  is let go first. Do not hand Sparkle the showing of scheduled finds again: it opens
  them behind the front app, or in front with the keyboard right after a start.
- `Scrollio/ScrollCore/`, input event handling and HID callbacks are hot paths: no
  avoidable allocations, no synchronous I/O, no heavy logging, no notifications, no UI or
  persistence work in them.
- Smooth scrolling has one path (`ScrollCore` -> `ScrollPoster`, see the code map). The
  scroll tap callback runs on the main thread, the display link on its own thread:
  `ScrollPoster` state is touched only under its lock, and only the main thread stops a
  session (`performRequestedStop`).
- Diagnostics go to the system log (`ScrollSystemLog`, category `scroll`; `LogiSystemLog`,
  category `logi`; `AppSystemLog`, category `app`: the app's own health: starts and stops,
  event taps that macOS turned off or that could not be created, recoveries): state
  changes, decisions and one line per scroll (or per roll of the thumb wheel, per pinch of
  the Zoom key, per hold of a gesture button the mouse tracks, per action a gesture runs,
  per recording, or two or three per use of the Shortcut Ring),
  never a line per wheel, pointer or key event, and
  no string built per event. Nothing a user types, and no path of a user's file, goes
  into a log. Use these, not `NSLog`: only they write to the app's subsystem.
  Reading it: `docs/troubleshooting.md`, "Diagnostics".
- A write to a Logitech device never runs on the main thread: `IOHIDDeviceSetReport` takes
  15 to 29 ms over Bluetooth and the main thread serves every event tap. Send through the
  session (`LogiReportWriter`: one serial queue per device, order kept); never call
  `IOHIDDeviceSetReport` directly.
- No setting is written to a Logitech mouse unless "Let Scrollio manage this mouse"
  (`Options.shared.logiMouseManaged`) is on, the user set that value and the value
  freshly read from the mouse differs. Apart from settings: a button is diverted for a
  binding and while a button is recorded, and given back when Scrollio pauses or quits
  and when the mouse is left to macOS (Mouse › Mice); a button that only an app binds,
  or that an app sets to "Default", is diverted or given back as that app comes to or
  leaves the front (so is raw XY tracking of a gesture button; `LogiUsageBootstrap`),
  and a diverted button that is down stays diverted until
  it is up (one that is down while the mouse handles it is diverted mid-press); a middle,
  Back or Forward button that is set under its standard number and that the mouse sends to
  another app is told to be an ordinary button again. The high-resolution mode of the
  wheel, once Scrollio used it, is switched off again whenever Scrollio lets the mouse go; a
  Logitech button action writes when its button is pressed; a cue of a gesture or of the
  Shortcut Ring plays a pulse and may switch the haptics on. Reading needs no switch. The header of
  `LogiDeviceSession` has the whole list; the Logitech Diagnostics window writes in debug
  builds only. A new kind of write needs a line in that header and in
  `docs/features.md`, "Logitech MX mice".
- ButtonCore, InputEvent, Shortcut and Keys share one meaning of recording, display,
  persistence and execution. When you change one, check the others.
- Only `AppRunController` (`Scrollio/Managers/`) starts and stops the cores (the scroll
  and button event taps and the Logitech sessions): launch, sleep and wake, fast user
  switching, lost Accessibility access, "Pause Scrollio", the end of a "Pause For" (its
  end is a moment, `pauseEnd`, looked at by `endPauseIfDue()`: it starts the cores as
  Resume does), a Logitech mouse that goes on refusing after the lock screen
  (`startAnew()`), quit. An active event tap that
  is not serviced freezes input system-wide: never leave one installed while the cores
  count as stopped, and never block the main thread while one runs. The pointer-movement
  tap of gesture holds (and of a Shortcut Ring that is held open, a held Precise Pointer,
  Drag to Scroll and Auto Scroll, and of a press that waits for its kind and whose Click
  uses the movement) is made on demand while the cores run; their stop releases it.
  ButtonCore's keys tap too: it exists only while a key is bound, a button holds a
  modifier or a key-started action is held. The tap of the screen zoom (`ScreenZoomTap`,
  at the HID place: only there does a changed zoom event count) exists only while "Reverse
  screen zoom" is on or a connected mouse has its wheel in the high-resolution mode.

## Strings

The app is written in English and translated into 14 languages (`knownRegions`, the table in
`scripts/localize.py` and `PreferencesLocalizationTests.languages` are the same list). There
are two string catalogs that must stay separate:

| File | Strings | Keys |
| --- | --- | --- |
| `Scrollio/Localizable.xcstrings` | Used from Swift with `NSLocalizedString` | Readable phrases (older keys) or identifiers: those of `SystemShortcut.Shortcut`, and by area `general-*`, `scrolling-*`, `buttons-*`, `mouse-*`, `gesture-*` / `gestures-*`, `ring-*`, `apps-*`, `about-*`, `preferences-*`, `main-menu-*`, `status-menu-*` / `status-item-*`, `intro-*`, `toast-*`, `key-recorder-*`, `key-name-*`, `open-target-*`, `thumb-wheel-*`, `logi-*`, `launch-location-*` |
| `Scrollio/mul.lproj/Main.xcstrings` | The storyboard (`Scrollio/Base.lproj/Main.storyboard`) | Interface Builder object ids (`AYu-sK-qS6.title`) |

- Every user-visible string is localized. In Swift use `NSLocalizedString(_:comment:)`,
  not `String(localized:)`: it is the app's own function (`LocalizedText`), which shows a
  string that a language does not have in English, where Foundation would show the key. A
  new key goes into `Localizable.xcstrings` with its English value (a build in Xcode
  extracts new keys) and a comment that says where it is seen and what each argument is:
  translators have nothing else.
- A new or changed English string is translated into every language in the same change
  (`scripts/localize.py export`, `fill`, `check`, `merge`; `docs/translating.md` has the
  rules): `PreferencesLocalizationTests` fails for a string that one of them lacks. English
  comes first: change it only for a reason, 14 translations hang on it.
- Never put a sentence together from pieces, compare a text with English, or change the case
  of a text in code: the order, the endings and the capitals are the language's. A list is
  joined by `InterfaceList`, sentences that follow one another by `LocalizedText.joined`.
  A count has its plural forms in the catalog (`variations` › `plural`) and one call,
  `String(format: NSLocalizedString(key, comment: ""), count)`; never `count == 1 ? … : …`.
- What only the debug build shows has `"shouldTranslate": false`. Not in the catalogs, and
  English in every language: the names of the suggested rings' shortcuts
  (`ShortcutRingSuggestions.json`; they are stored with the ring as names the user can
  change), Logitech's own names of controls, the diagnostics, logs, `Acknowledgements.txt`
  and the release notes.
- A layout has room for a text 40 % longer than the English, or the text has its limit in
  `scripts/localize.py` (`ROOM`). How to see it: `docs/development.md`, "Other languages".
- Never rename a key that code, saved settings or Interface Builder uses, and never edit
  an object id by hand. A `SystemShortcut.Shortcut`'s `identifier` is its key: menus and
  the Buttons pane show `NSLocalizedString(identifier, …)`.
- The English values in `Main.xcstrings` override the storyboard's text: a storyboard
  title is changed in both places. When a storyboard element is deleted, remove its
  entries.
- `Localizable.xcstrings` stays byte-stable: a script that edits it writes
  `json.dumps(obj, ensure_ascii=False, indent=2, separators=(",", ": ")) + "\n"`.
  `Main.xcstrings` is in Xcode's own format (`"key" : value`): edit it in Xcode, or keep
  that format.
- Keep the modifier symbols ("⌘ Command", "⌥ Option", "⌃ Control", "⇧ Shift") and the
  product names (Scrollio, SmartShift, Logi Options+, MX Master, HID++) as they are.
  Mission Control, Accessibility and everything else of macOS has macOS's name in each
  language.
- `PreferencesLocalizationTests` checks, for English and each language that has a
  translation (`locales`), that every string of both catalogs is there with its plural
  forms, takes the arguments of its call site, keeps the signs that stay, calls the places
  of Settings as the sidebar does, and is in the build; and that both catalogs are written
  their one way. The keys of the preference panes, the sidebar, the menus and the Welcome
  Guide are listed there too (one array per area: `generalKeys`,
  `scrollingKeys`, `buttonsKeys`, `gesturesKeys`, `ringKeys`, `mouseKeys`, `appsKeys`, `windowKeys`,
  `menuKeys`, `introKeys`), and the arguments that each call of `String(format:)` passes
  (`formatArguments`). Add a new key to the array of
  its area, and a formatted one to `formatArguments` too: several keys are built from
  variables, and a missing one would only show up as the raw key in the UI. The test
  reads the rule from the catalog: a key written as an identifier (`ring-freeze-pointer`)
  that is in no array fails it (the names of the recorder's icons,
  `key-recorder-icon-name-*`, are `ShortcutIconChooserTests`'). A key no code uses any
  more goes from the catalog and from its array together.
- Words in the interface: one vocabulary everywhere the window speaks (the Settings
  window, the menus, the Welcome Guide, the toasts).
  - Name a place as the sidebar does ("Buttons", "Shortcut Ring"), and an app's part as
    "Safari › Buttons".
  - Never write "pane", "part", "general", "everywhere" or "while … is in front" in text a
    user reads. Write "in Safari" and "in other apps".
  - A switch that follows a pane: "Use settings from <Pane>"; on, its line says "Changes
    under <Pane> apply to <App> too." A pop-up item that follows one: "Same as <Pane>".
  - Every jump inside Settings says "Show in <Place>" ("Show in Gestures", and "Show in
    Safari › Gestures" for an app's place); "Open …" only for places outside Scrollio
    ("Open System Settings").
  - Buttons say "Default", with the effect in parentheses where it is known ("Default
    (Back)"). The places of Gestures and of the Shortcut Ring say "No Action".
  - What macOS does by itself: "the way macOS does", or "Left to macOS".
  - A factor next to a slider is written by `FactorText`: one decimal, and a second only
    when it is not zero ("6.5×", "1.0×", "1.25×"), with the region's decimal mark. A number
    with a unit ("1000 DPI", "40%") and a factor inside a sentence ("5×") stay whole.
  - One tagline, the key `about-tagline`: General's card, the About panel and the Welcome
    Guide's first step read it, and README's first line is the same sentence
    (`ReleaseReadinessTests`). It promises only what a new installation does.
  - The exact runtime rule is written only in `docs/features.md`: scrolling follows the
    app under the pointer, while buttons, gestures and the ring follow the app in front.
- The tests run in English, whatever language the Mac has (`"language"` in the test plan
  `Debug`, which wins over `-testLanguage`). The plan `DebugInLanguage` runs them in the
  language of `-testLanguage`: for the render tests, `PreferencesLocalizationTests` and
  `ShortcutRingSuggestionKeysTests` (its names are English in every language); most others
  read English.
- Adding a language: `knownRegions` in the project, the table `LANGUAGES` in
  `scripts/localize.py` (its plural forms, quotation marks and ellipsis as macOS has them),
  `PreferencesLocalizationTests.languages`; then translate both catalogs as
  `docs/translating.md` says, and look at every pane, sheet, menu and step of the Welcome
  Guide in it (`docs/development.md`, "Other languages").

## Verification

Choose by risk, and run it: reading the code is not verification.

| Change | Minimum | Also |
| --- | --- | --- |
| Docs, agent files | `git diff --check`, check paths and links | search for old paths |
| Swift logic | the related `ScrollioTests` class | full test run |
| New, moved or deleted Swift file; project or target change | Debug build | related tests |
| ScrollCore hot path | `TrackpadGestureTests`, `ScrollClassicPathTests`, `ScrollMotionTests`, `ScrollFilterTests`, `ScrollPoster*Tests`, `ScrollSystemLogTests` | full run; by hand: scroll and read the `scroll` log |
| ButtonCore, Shortcut, InputEvent | `ButtonBindingTests`, `InputProcessorTests`, `ShortcutExecutorFixesTests`, `ShortcutExecutorOpenTargetTests` | by hand: the Buttons pane |
| App lifecycle (`AppRunController`, `AppDelegate`, status-bar menu) | `AppRunControllerTests`, `StatusMenuTests` | by hand: sleep and wake, another user, Pause / Resume, a "Pause For" that ends by itself (also across a sleep), Accessibility turned off and on |
| Logi, HID | the `ScrollioTests/Logi*` tests and the boundary lint | real-device tests and the `logi` log, by hand |
| `WindowManager`, what a window or a pane keeps alive | `ClosedWindowTests` | the same class optimized (see Commands) |
| Preferences panes | the pane's `Preferences*Tests` (for Mouse the classes of `MousePreferencesTests.swift`), the classes of `PreferencesWindowTests.swift` | by hand: look at the pane (its render test can draw it); previews stop when it is hidden |
| The Shortcut Ring (`Scrollio/Ring/`, its hooks in `InputProcessor`) | the classes of `ShortcutRingTests.swift`, `ShortcutRingControllerTests.swift` and `ShortcutRingDropsTests.swift`, `InputProcessorTests`, `PreferencesRingTests` | by hand, on a screen: open it with a button and with a key, both ways of choosing, at a screen edge, over a full-screen app; that the app in front keeps the keyboard (`ShortcutRingRenderTests` only draws it) |
| UI text, translations | `PreferencesLocalizationTests`; for a translation `scripts/localize.py check` on its exported file (`docs/translating.md`) | the render tests in the longest languages (German, Russian) and `text-fit.tsv`; dark mode |
| `scripts/`, licence and notices, `Acknowledgements.txt`, the DGCharts exclusion | `ReleaseReadinessTests`, `bash -n` on the script, `scripts/install.sh --check` | a Release build; `scripts/release.sh --check` when the owner asked (it signs with the Developer ID) |
| The updater (`Scrollio/Update/`, the Sparkle keys of `Info.plist`, `scripts/release-lib.sh`) | `UpdateCenterTests`, `PreferencesGeneralTests`, `StatusMenuTests`, `MainMenuTests`, `ReleaseReadinessTests` | the library's functions on a copy of a Release build with the "Apple Development" certificate; a real update can only be seen with a released copy and a newer release |
| The settings file (`SettingsFile`, `SettingsFileCenter`, `SettingsImportSheet`), a new or changed stored setting | the classes of `SettingsFileTests.swift`, `PreferencesGeneralTests` | by hand: Export…, Import… of that file and of one whose button runs a script, Restore…; the render test draws the sheet |

- A bug fix gets a regression test that covers the old failure. If it cannot be automated,
  say why, what was checked by hand or by reading, and what still has to be confirmed by
  hand.
- Prefer testable shapes: pure logic, planners, packet builders, small injected seams and
  test doubles. Do not widen an API only for a test.
- Under XCTest every real effect is inert unless a test asks for it: posting an event, an
  event tap, the pointer, a toast, opening an app or a file, a save or open panel, the
  app's real preferences, its folder in Application Support.
  New code that reaches out of the process gets a seam whose default does nothing while
  `AppRuntime.isRunningXCTest` (as `ShortcutExecutor.post`), so a test that forgets to
  replace it does nothing to the Mac it runs on; `TestIsolationTests` lists the files
  that may hold such a call.
- A test that stores settings takes its store from `TestDefaults` (a temporary folder,
  removed with the test) and hands it to `Options.defaults` or the pane's own seam. Never
  `UserDefaults(suiteName:)` with a name (it leaves a file in `~/Library/Preferences`
  for every test) and never `UserDefaults.standard`.
- A change to anything persisted needs a canary or migration test, or a clear statement
  of the risk. A retired setting's UserDefaults key goes into
  `ScrollSettingsCleanup.retiredDefaultsKeys` (removed on load) and is never reused.
- A setting the app starts to store is put on one of the two lists of `SettingsFile`:
  `exportedKeys` (a settings file holds it, an import replaces it; give it its type
  check and a line in the sheet's summary) or `leftOut` (it stays on this Mac, with the
  reason). `SettingsFileFormatTests` fails while it is on neither. What could make the
  app reach further than its panes can (a switch that lets it write to a device, a
  path it runs, anything of the updater or of a permission) is either left out or
  shown in the sheet before the import, never imported unseen.

## What needs the user's go-ahead

Do these only when the user asked for them explicitly:

- Anything with real hardware or the live system: real-device tests
  (`xcodebuild -scheme Debug -testPlan DebugWithDevice -destination 'platform=macOS' test`,
  mouse connected; the plan itself tells the tests that a mouse is there), HID traffic (the probes in `tools/hidpp/` among it), posting synthetic
  input events, launching the app while an installed copy runs, anything that depends on
  the Accessibility permission.
- Changes to signing, entitlements or notarization. Creating, moving, deleting or pushing
  a tag. Anything with the update key (`scripts/update-key.sh create`, `export`,
  `import`; Sparkle's `sign_update` or `generate_keys` against the keychain), and changes
  to `SUPublicEDKey`, the update feed or the Sparkle settings in `Info.plist`.
- Changes to how existing settings are read, to persistence formats or to permission
  prompts.
- Pushing, publishing, or anything visible outside this machine.

This is not a checklist for ordinary tasks: mention it only when such an action is part
of the request.

## Reporting

Say why the change was made, what verification you actually ran, which relevant
verification you could not run, and the risks that remain. Nothing else.

<div align="center">

<img src="assets/readme/app-icon.png" alt="Scrollio's icon: a white mouse on a purple tile" width="140" height="140">

# Scrollio

**Smooth scrolling and shortcuts for any mouse.**

A menu bar app for macOS. The wheel glides, buttons get a job, and an app can have its own settings.

<a href="https://github.com/Scorpio3310/scrollio/releases/latest"><img src="https://img.shields.io/badge/Download-Scrollio%20for%20Mac-6B4FC4?style=for-the-badge&logo=apple&logoColor=white" alt="Download Scrollio for Mac"></a>

![Latest version](https://img.shields.io/github/v/release/Scorpio3310/scrollio?label=version&color=6B4FC4) ![macOS 14 or later](https://img.shields.io/badge/macOS-14%2B-black?logo=apple) ![Licence: CC BY-NC 4.0](https://img.shields.io/badge/licence-CC%20BY--NC%204.0-lightgrey)

[Why Scrollio](#why-scrollio) · [Install](#install) · [Features](#features) · [Privacy](#permissions-and-privacy) · [Documentation](#documentation) · [Licence and credits](#licence-and-credits) · [Website](https://scrollio.klemenc.dev/)

</div>

---

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/scrolling-dark.png">
  <img src="assets/readme/scrolling-light.png" alt="Scrollio's settings on Scrolling: a drawing of a mouse and a moving preview of a page, smooth scrolling on, the Smooth feel chosen and the speed at 6.5×" width="840">
</picture></p>

## Why Scrollio

A mouse wheel moves a page in steps. Scrollio makes it glide, and puts your shortcuts under the hand that is already on the mouse. It works with any mouse.

<table>
<tr>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-buttons-dark.png">
  <img src="assets/readme/tile-buttons-light.png" alt="The buttons of an MX Master 4 in the order they sit on the mouse, each with its action; the gesture button is chosen" width="400">
</picture><br><b>A job for every button</b><br>A click, a double click and a hold can each do something else: a shortcut, a system action, an app or a web page to open.</td>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-gestures-dark.png">
  <img src="assets/readme/tile-gestures-light.png" alt="Gestures: the mouse moves left with its gesture button held, and the desktops slide" width="400">
</picture><br><b>Mouse gestures</b><br>Hold a button and move the mouse to switch desktops, open Mission Control and more.</td>
</tr>
<tr>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-ring-dark.png">
  <img src="assets/readme/tile-ring-light.png" alt="The Shortcut Ring in Settings: eight shortcuts in a circle, each with its icon and its name" width="400">
</picture><br><b>Shortcut Ring</b><br>Eight shortcuts around the pointer, with your own icons and colors. Hold and move towards one, or press and click.</td>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-app-dark.png">
  <img src="assets/readme/tile-app-light.png" alt="Safari's page in Apps, with its own Scrolling, Buttons, Gestures and Shortcut Ring" width="400">
</picture><br><b>Each app its own way</b><br>An app can have its own scrolling, buttons, gestures and ring. Scrollio suggests rings for 100 apps.</td>
</tr>
<tr>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-thumb-wheel-dark.png">
  <img src="assets/readme/tile-thumb-wheel-light.png" alt="The thumb wheel's settings: it switches desktops and follows the wheel" width="400">
</picture><br><b>A thumb wheel that does more</b><br>Scroll sideways, zoom, switch tabs or desktops, go back and forward, or set the volume.</td>
<td valign="top" width="50%"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/tile-mouse-dark.png">
  <img src="assets/readme/tile-mouse-light.png" alt="The Mouse settings: an MX Master 4, connected, its battery at 75%" width="400">
</picture><br><b>Logitech MX settings</b><br>Battery, pointer speed, wheel mode and haptics of an MX mouse, in the same window.</td>
</tr>
</table>

In 15 languages, signed and notarized by Apple, and it updates itself. No account, no analytics. Scrollio is based on [Mos](https://github.com/Caldis/Mos) by Caldis and is for non-commercial use ([Licence and credits](#licence-and-credits)).

<a name="-download-and-first-launch"></a>

## Install

Download `Scrollio-<version>.dmg` from the [Releases page](https://github.com/Scorpio3310/scrollio/releases/latest), open it and drag **Scrollio** to Applications. To build it yourself, see [Build from source](docs/development.md#build-from-source).

Or with [Homebrew](https://brew.sh), which downloads the same disk image:

```bash
brew install --cask scorpio3310/tap/scrollio
```

If Scrollio is already in Applications, it updates itself and needs no Homebrew. To use Homebrew all the same, quit it and move it to the Trash first; your settings stay.

It needs:

- A Mac with macOS 14 or later, Apple silicon or Intel. [Trackpad-style scrolling](docs/scrolling.md#trackpad-style-scrolling-beta) needs macOS 27.
- Any mouse. Battery, pointer speed, wheel mode and haptics are for Logitech MX mice.

Scrollio is in English, German, French, Spanish, Italian, Portuguese (Brazil), Dutch, Polish, Russian, Turkish, Slovenian, Japanese, Korean and Chinese (Simplified and Traditional). It follows the language of your Mac. If a word reads wrong, [here is how to put it right](docs/translating.md).

### First launch

1. Open Scrollio from Applications. macOS asks once whether to open an app from the internet.
2. The Welcome Guide opens. **Open Accessibility Settings** takes you to the right list in System Settings: turn on Scrollio there.
3. If you come from Logi Options+, the guide offers to bring your settings over. Then choose how scrolling feels, and whether Scrollio opens at login. From then on it is in the menu bar.

> [!NOTE]
> On macOS 27.3 and later the list is called **System & App Protection Override**. Click **+** below it, choose Scrollio and click **Override System Protections** (not "Choose Apps"), confirm macOS's warnings and enter your password.

Until Scrollio has this access, it changes no scroll, button or key event. If Mos, the app Scrollio is based on, is running, Scrollio quits it once the access is there, and says so ([Menu bar](docs/features.md#menu-bar)).

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/welcome-guide-dark.png">
  <img src="assets/readme/welcome-guide-light.png" alt="The Welcome Guide: choose how scrolling feels, from Direct to Float" width="700">
</picture></p>

<details>
<summary><b>Check a download before you open it</b></summary>

<br>

A release is signed with the author's Developer ID (team `8C592KLVN6`) and notarized by Apple. A download from anywhere else, or one signed by anyone else, is not an official build. Homebrew downloads the same disk image and compares its SHA-256 by itself.

```bash
# the same sum as in the release notes
shasum -a 256 ~/Downloads/Scrollio-<version>.dmg
# "accepted", "source=Notarized Developer ID"
spctl -a -vv -t open --context context:primary-signature ~/Downloads/Scrollio-<version>.dmg
```

And the app, once it is in Applications:

```bash
# "accepted", "source=Notarized Developer ID"
spctl -a -vv /Applications/Scrollio.app
# "TeamIdentifier=8C592KLVN6"
codesign -dv --verbose=2 /Applications/Scrollio.app 2>&1 | grep -E "Authority|TeamIdentifier"
```

Later versions arrive as [updates](docs/features.md#updates). Only 1.0.0 has to be replaced by hand.

</details>

## Features

### Smooth scrolling

Five feels, from Direct to Float, set how long a page glides on, and Speed sets how far one click moves it. Hold a key to scroll faster, slower or sideways, or to zoom. The wheel can go the other way without turning the trackpad round.

**Trackpad-style scrolling (Beta)** goes further: pages glide the way they do under two fingers and bounce softly at their end. [What it does, and its limits](docs/scrolling.md#trackpad-style-scrolling-beta).

### Buttons and keys

Give a mouse button, or a key with modifiers, a shortcut, a system action, an app or a web address to open, or one of your shortcuts from the Shortcuts app. **Drag to Scroll** moves the page with your hand, **Auto Scroll** scrolls on its own, and **Precise Pointer** slows the pointer down while you hold it. [More on buttons](docs/features.md#buttons-and-keys).

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/buttons-dark.png">
  <img src="assets/readme/buttons-light.png" alt="Buttons with an MX Master 4: a drawing of the mouse with the gesture button lit, and the mouse's buttons in the order they sit, each with its action or with Default and what the button does by itself" width="840">
</picture></p>

### Gestures and the Shortcut Ring

[A gesture](docs/features.md#mouse-gestures) is a button you hold while you move the mouse: each direction has an action, and the desktops can follow your hand or switch faster than macOS does it. [The ring](docs/features.md#shortcut-ring) opens around the pointer with a button or a key, and you choose its eight shortcuts. Change them right on the ring, give it colors, pick from about 200 icons or use pictures of your own. If you come from Logi Options+, your Actions Rings come along.

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/ring-edit-dark.png">
  <img src="assets/readme/ring-edit-light.png" alt="Shortcut Ring with one shortcut open beside the ring: its keys, its name, its color and a choice of icons. Each of the eight shortcuts has a color of its own" width="840">
</picture></p>

### Settings for each app

An app follows your settings or has its own: scrolling (or left to macOS), buttons, the thumb wheel, gestures and a Shortcut Ring. For 100 apps Scrollio suggests a ring with their own shortcuts.

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/app-dark.png">
  <img src="assets/readme/app-light.png" alt="Safari's page in Apps, on its Shortcut Ring: Safari's own ring around its icon, with suggested shortcuts such as New Tab, Reload, Back and Forward" width="840">
</picture></p>

### Logitech MX mice

See the battery, and set the pointer speed, the wheel's mode and the haptics. Scrollio changes nothing on the mouse until you turn on **Let Scrollio manage this mouse**. The drawings show your model: MX Master 4, MX Master 3 and 3S, MX Master 2S, MX Anywhere 3 and 3S or MX Vertical, and a plain mouse for any other. [More on MX mice](docs/features.md#logitech-mx-mice).

<p align="center"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/mouse-dark.png">
  <img src="assets/readme/mouse-light.png" alt="The Mouse settings with an MX Master 4: the mouse and its battery, Let Scrollio manage this mouse, pointer speed in DPI, and the scroll wheel's mode, SmartShift sensitivity and click firmness" width="840">
</picture></p>

### In the menu bar

The menu shows the battery, pauses Scrollio (also for 15 minutes or an hour) and turns smoothing on or off for the app you are in. Your settings [fit in one file](docs/features.md#settings-file) that you can import on another Mac.

## Permissions and privacy

- **Accessibility** access is the one permission Scrollio asks for: without it macOS lets no app read or change what a mouse does. On macOS 27.3 and later it is called System & App Protection Override. macOS then warns that it can't protect your data from an app allowed this way, and shows in the menu bar that Scrollio is accessing the keyboard and mouse: [what that means](docs/privacy.md#macos-273-and-later).
- **No tracking**: no analytics, no crash reporter, no account. The only network request is the update check, once a day if you allow it. It sends none of your settings or data.

The whole of it: [Permissions and privacy](docs/privacy.md).

## Documentation

| Document | What is in it |
| --- | --- |
| [Smooth scrolling](docs/scrolling.md) | The feels, the keys that change a scroll, Trackpad-style scrolling |
| [Features in detail](docs/features.md) | Buttons, gestures, the ring, the thumb wheel, MX mice, the menu bar, updates |
| [Permissions and privacy](docs/privacy.md) | What Scrollio asks macOS for, and what it reads, keeps and sends |
| [Uninstalling and diagnostics](docs/troubleshooting.md) | Removing Scrollio completely, keys that do nothing on macOS 27, and reading its log |
| [Building and releasing](docs/development.md) | Building from source, and how a release is made |
| [Translating](docs/translating.md) | How Scrollio is translated, and how to put a word right |
| [Changelog](CHANGELOG.md) | What changed in each version |

## Contributing and security

Scrollio is one person's project. Issues are welcome; pull requests are read, but may wait, and not every one will be merged: [CONTRIBUTING.md](CONTRIBUTING.md). A security problem is reported privately, not in an issue: [SECURITY.md](SECURITY.md).

<a name="-licence-and-credits"></a>

## Licence and credits

Scrollio is a modified version of **[Mos](https://github.com/Caldis/Mos)** by **Caldis**
and its contributors.

- Mos: Copyright © 2017–2026 Caldis and contributors.
- Scrollio's changes: Copyright © 2026 Nik Klemenc.

Mos is licensed under the
[Creative Commons Attribution-NonCommercial 4.0 International licence (CC BY-NC 4.0)](https://creativecommons.org/licenses/by-nc/4.0/),
and so is Scrollio. [LICENSE](LICENSE) holds these notices and the full text of the
licence.

**This work has been modified.** Scrollio is not the original Mos. Among the changes: a
new name, icon and bundle identifier; a reworked smooth-scrolling engine and simpler
scroll settings; the "Follow the hand" gesture mode; the Shortcut Ring; settings for each
app (buttons, gestures and a ring, with suggested rings for 100 apps); the thumb wheel's
actions; settings for Logitech MX mice (pointer speed, wheel, haptics, press force) and
gestures tracked by the mouse; the Mouse and Gestures panes, a battery in the menu bar, a main menu and a new
Welcome Guide; the texts written anew in English and translated from there; the original website and release tooling
removed, and updates set up anew (Sparkle 2, fed from this repository's GitHub
releases); macOS 14 as the minimum. The history of Mos up to
the fork is in its own repository, in its
[changelog](https://github.com/Caldis/Mos/blob/master/CHANGELOG.md) and its git history.

**Non-commercial use only.** Neither Scrollio nor anything derived from it may be used
for commercial purposes.

Caldis and the contributors to Mos do not endorse Scrollio and are not responsible for
it. Scrollio comes with no warranty.

### Acknowledgements

- [Mos](https://github.com/Caldis/Mos), the project Scrollio is built on.
- [Mac Mouse Fix](https://github.com/noah-nuebling/mac-mouse-fix) by Noah Nübling, the
  reference for the events behind "Follow the hand" and the thumb wheel's "Follow the
  wheel", which makes the same swipe. Scrollio's code for it is its own,
  written from what Mac Mouse Fix's source shows, and so derived from it: the layout of
  the Dock swipe events (the event fields, and the HID event the Dock reads on macOS 27),
  the motions that open Mission Control, Show Desktop and Launchpad (Apps) and their signs,
  the empty event that follows each of them, the 63 pt gap the Dock draws between two
  desktops, how a swipe's progress scales with the number of desktops, sending the final
  event again after 0.2 and 0.5 seconds, the travel after which a hold locks to a
  direction, and the pointer's late jump after it is moved back on macOS 27.
- [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher), a second
  reference for the format of the same events and its pitfalls (MIT licence).
- [LinearMouse](https://github.com/linearmouse/linearmouse), with Mac Mouse Fix the
  reference for the gesture events of a trackpad that Zoom and Smart Zoom send: the event's
  type and its fields; and, with Solaar and logiops, for the high-resolution mode of a
  Logitech wheel (MIT licence).
- [Solaar](https://github.com/pwr-Solaar/Solaar), a reference for the Logitech HID++
  protocol: battery, pointer speed, the wheel, haptics, press force and the flags of a
  button's reporting. The names of the Logitech controls and the list of Logitech
  receivers are Solaar's tables (`special_keys.py` and `base_usb.py`), taken over with
  Mos. Solaar is licensed under the GNU General Public License, version 2.
- [OpenLogi](https://github.com/AprilNEA/OpenLogi), a reference for the same HID++
  features (pointer speed, battery, haptic feedback, press force, SmartShift), for the
  layout of an error answer, and for gestures tracked by the mouse: the haptic waveforms
  that are played and the jump in the first movement sample.
- [logiops](https://github.com/PixlOne/logiops), a reference for gestures tracked by the
  mouse (a button's raw movement and the haptic pulses).
- [Mouser](https://github.com/TomBadash/Mouser), a reference for battery, press force,
  the wheel and gestures tracked by the mouse.
- [IOHIDFamily](https://github.com/apple-oss-distributions/IOHIDFamily), as Apple publishes
  it: how macOS accelerates a wheel, and the figures of it, so that one click of the
  High-resolution wheel scrolls as far as an ordinary one (Apple Public Source License 2.0;
  Scrollio's code for it is its own).
- [Smoothscroll for websites](https://github.com/galambalazs/smoothscroll-for-websites),
  credited by Mos for its approach to smoothing.
- [Charts](https://github.com/danielgindi/Charts) (DGCharts, Apache License 2.0) draws
  the graph of the debug build's Scroll Monitor. The release app is built without it.
- [Sparkle](https://github.com/sparkle-project/Sparkle) (MIT licence) is the updater of
  the released app: it is embedded as it is distributed, and its helper programs are
  signed with Scrollio's Developer ID. Its licence names the code it includes, among it
  the [Ed25519 implementation](https://github.com/orlp/ed25519) by Orson Peters.

The same list, with the licences of Charts and Sparkle, is in
[Scrollio/Acknowledgements.txt](Scrollio/Acknowledgements.txt), which is part of the app
and of the disk image.

---

## Not affiliated

Scrollio is not affiliated with or endorsed by Apple or Logitech. Apple, Mac and macOS
are trademarks of Apple Inc.; Logitech, MX Master, Logi Options+ and the other Logitech
product names used here are trademarks of Logitech.

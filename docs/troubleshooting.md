# Uninstalling and diagnostics

## Uninstall

1. Quit Scrollio: "Quit Scrollio" in its menu bar menu, or ⌘Q while its Settings window is
   in front. Quitting gives a Logitech mouse its buttons back.
2. Move Scrollio from the Applications folder to the Trash.
3. In System Settings › Privacy & Security › Accessibility (on macOS 27.3 and later: ›
   System & App Protection Override), select Scrollio and remove it with the minus
   button. In System Settings › General › Login Items, remove Scrollio if
   it is listed.
4. Delete its settings:

   ```bash
   defaults delete com.nikklemenc.Scrollio
   defaults delete com.nikklemenc.Scrollio.toast
   ```

5. Delete what the updater kept: a downloaded update, and what macOS stores for the
   app's web requests.

   ```bash
   rm -rf ~/Library/Caches/com.nikklemenc.Scrollio ~/Library/HTTPStorages/com.nikklemenc.Scrollio ~/Library/HTTPStorages/com.nikklemenc.Scrollio.binarycookies
   ```

6. Delete the settings from before an import, if you ever imported a settings file (the
   folder is only there then). Settings files you exported are where you saved them.

   ```bash
   rm -rf ~/Library/Application\ Support/com.nikklemenc.Scrollio
   ```

Installed with Homebrew: `brew uninstall --cask scrollio` does steps 1 and 2 and removes
the login item; macOS asks once whether Terminal may control System Events, which is how
Homebrew removes it. `brew uninstall --cask --zap scrollio` also moves to the Trash what
steps 4 to 6 delete. The entry under Accessibility (step 3) is yours to remove either way.

What stays, because it was never Scrollio's to keep:

- Values written to a Logitech mouse (pointer speed, wheel mode, haptics and so on)
  are stored in the mouse. Change them with Logi Options+, or with Scrollio before you
  remove it.
- "Tracking speed" and "Pointer acceleration" are macOS settings: System Settings › Mouse.

## Keys do nothing, or a Logitech mouse is not recognized, although General says "Allowed"

Seen on macOS 27.3: the wheel is smooth and ordinary mouse buttons work, but the keys of
"While you hold a key" in Scrolling do nothing as soon as another app is in front, nor does a
mouse button set there, and neither does a key you set in Buttons. Mouse shows no Logitech
mouse, although one is connected. The menu bar icon may be dimmed, and
General may say "Scrollio couldn't start and is trying again", with "Allowed" under
Permissions all the same: the access it shows is there, but macOS has a second list for apps
that listen to the keyboard, and Scrollio is switched off in it.

General then has a second row under Permissions, "Input Monitoring", with "Open System
Settings"; Mouse and Buttons say it under their card, and the Welcome Guide in its permission
step. Without that row this is not the cause.

In System Settings › Privacy & Security › Input Monitoring switch Scrollio on (if it is not in
the list, add it with +), then quit Scrollio and open it again. Scrollio does not ask for this
by itself, and macOS normally
needs no switch there: the access under Accessibility (System & App Protection Override)
covers it. The `app` log (below) has one line about it, "macOS does not let Scrollio listen to
the keyboard".

## A button of a Logitech mouse does nothing, or "+" does not record it

Look under the mouse's card in Buttons. If an orange line there names Logi Options+, that is most
likely why, also when you quit Logi Options+: its background agent goes on running, takes
the buttons, and comes back when you end it in Activity Monitor. One user with an MX Master
2S could not record the two side buttons until Logi Options+ was gone.

1. In System Settings › General › Login Items & Extensions, turn Logi Options+ off in the
   list of apps that run in the background ("Background App Activity" on macOS 27; it can
   be listed under Logitech's name).
2. Restart the Mac.
3. If the line is still there, remove Logi Options+ with Logitech's uninstaller.

The same goes for Logitech Options and Logitech G HUB. Without that line another mouse app
can be the reason: see "Another mouse app can take a button" under
[Buttons and keys](features.md#buttons-and-keys).

Some mice, such as the MX Master 3 and the M720 over Bluetooth, tell the Mac that they are a
keyboard too. While the screen is locked or you type a password, macOS lets no app talk to
them. If such a mouse connects then, it works as a plain mouse until that is over, and a few
seconds longer. If you quit or pause Scrollio at such a moment, or leave the mouse to macOS, a
button it had can stay dead: switch the mouse off and on.

## The wheel scrolls much too far while Scrollio is paused or not running

This can happen with "High-resolution wheel (Beta)" on (Mouse › Scroll wheel). The mouse
reports small turns of its wheel then, and macOS takes each of them for a whole click.
Scrollio gives the mouse its ordinary mode back when it pauses or quits, but it cannot
when it crashed or was force quit, or when the mouse was asleep or out of reach at that
moment.

Resume Scrollio, or start it again: it reads the wheel as before, and gives the mode back
the next time it pauses or quits. To have an ordinary wheel for good, turn
"High-resolution wheel (Beta)" off first.

## Diagnostics

Scrollio writes what it did to the macOS system log, subsystem `com.nikklemenc.Scrollio`
(`com.nikklemenc.Scrollio.debug` for the debug build), in three categories. They stay
small: no line is written per wheel or pointer event, and no line says which key was
pressed.

```bash
# the last ten minutes
log show --last 10m --predicate 'subsystem == "com.nikklemenc.Scrollio"'
# one category, the last hour
log show --last 1h --predicate 'subsystem == "com.nikklemenc.Scrollio" AND category == "app"'
# live
log stream --predicate 'subsystem == "com.nikklemenc.Scrollio" AND category == "scroll"'
```

- `scroll`: one line per finished scroll, what the wheel asked for and what was sent:

  ```text
  scroll: 5 wheel events 2140 px in -> 83 frames 2134 px out (largest 94), wheel 44 ms,
  glide after the last event 1389 ms, Duration 4.50 (tau 230 ms), trackpad-style off, ended: glided out
  ```

  `trackpad-style` says whether the scroll was sent as a trackpad's: `off`; `on (2
  gestures)`, with the number of touches it was made of; `off (not sent to this app)` for
  the apps that are left alone while the switch is on, and for every app before macOS 27;
  `off (a sideways scroll)` for a sideways scroll while it is on. (With it on, the
  Duration and the tau in the line played no role.)
  The line ends with why the scroll ended: glided out, left click, a finger on the
  trackpad, the wheel went on in another app, trackpad-style was switched, the wheel
  turned between up-down and sideways, the Zoom key took the wheel, the scroll tap was
  restarted, ended by the keeper, the display link sent no frames, or stopped. With
  "High-resolution wheel (Beta)" on it goes on with how far the wheel turned, in clicks:
  `high-resolution wheel: 3.0 clicks`. Also one `thumb wheel:` line per roll of
  the sideways wheel: what the wheel sent, the action and its speed, and the steps that
  ran (`1 step next, sent nothing` when the step's keys were not sent: "Move left a
  space" or "Move right a space" is switched off in System Settings). With Follow the
  wheel the line lists each swipe instead: how far it went, how it ended
  and how long the Space took to change, "late" when that was after the wait for it,
  "no change", or "stopped" when Scrollio stopped first; where no swipe could be made
  and the desktops went in steps, the steps. A roll's line is written once its steps
  ran and its swipes ended, so with Follow the wheel it can come up to three seconds
  after the roll, and after a later roll's line. For any action the line ends with the
  stray ticks it held and dropped. A copy you built yourself with `scripts/install.sh`,
  and the debug build, follow it with a `thumb wheel trace:` line for a roll that runs
  an action (each event's gap in ms and its lines, 128 at most; the wheel is tuned from
  it, and a released copy never writes it). Also one `drag to scroll:` line per use of
  Drag to Scroll (how long it was held, how far the hand went, what was sent, the glide's
  start speed and length, and why it ended) and one `auto scroll:` line per use of Auto
  Scroll (held or clicked, how long, what was sent, its top speed, and what ended it),
  and one `zoom:` line per turn of the wheel with the Zoom key held, until it rests
  (`zoom: 6 wheel events -> 27 frames, x1.98 in 0.45 s, ended: the wheel rested`: how much
  Scrollio asked for; what became of it is the app's choice). Also at
  most one line per reason every 3 seconds while wheel events are let through unsmoothed
  (trackpad events, a remote desktop, smoothing off for that event or that axis, no
  display link, a display link that sends no frames, no right to post events, a Step or
  Speed that is not a number).
- `logi`: what a Logitech mouse reported (battery, pointer speed, haptics, press force,
  wheel settings, the wheel's high-resolution mode), each decision to write a value or not
  and why, the read-back after a
  write, requests the mouse refused or did not answer, gesture haptic cues, and slow
  writes. A button the mouse did not take for Scrollio three checks in a row gets one
  line (`Button 0x00C3 Gesture: the mouse did not take its divert 3 times in a row …`);
  it is asked for again at each check (Settings opens, the mouse connects) and does what
  it does without Scrollio until the mouse takes it. A gesture button that the mouse
  tracks itself writes one line per press
  (`raw XY: CID 0x01A0 released after 14 samples`). A mouse is named by its model, as the
  mouse reports it; never by a name you gave it in the Bluetooth settings. For a
  receiver: whether its connection reports were on or had to be switched on, what each
  of its six places answered when Scrollio started, where a mouse was found, and each
  time a device connects or disconnects. When Scrollio starts and each time a mouse
  connects, one line with its buttons: how it is connected, which buttons come from the
  mouse itself, which arrive as ordinary mouse buttons, and which it already had diverted
  (sent to a program instead of macOS) or remapped, by another app or by a run of Scrollio
  that crashed; and one when you start to record a button, with what the mouse was asked
  for:

  ```text
  [USB Receiver] Receiver connection reports: were off, switched on
  [USB Receiver] Receiver slots: connected: 2; not connected (asleep, off or out of range): 1; empty: 3, 4, 5, 6
  [USB Receiver] Receiver: mouse in slot 2
  [MX Master 3S slot 0x02] Disconnected (the receiver says so)
  [MX Master 2S slot 0xFF] Buttons over Bluetooth: 8 of 8 read, buttons feature at index 0x0A; come from the mouse itself when Scrollio asks: 0x00C3 Gesture, 0x00C4 Smart Shift, 0x00D7 Virtual Gesture; arrive as ordinary buttons: 0x0052 Middle, 0x0053 Back, 0x0056 Forward; cannot be asked for: 0x0050 Left, 0x0051 Right; found diverted: 0x0053 Back
  [MX Master 2S slot 0xFF] Recording a button over Bluetooth: asked the mouse for 0x00C3 Gesture, 0x00C4 Smart Shift, 0x00D7 Virtual Gesture; 0x0052 Middle, 0x0053 Back, 0x0056 Forward arrive as ordinary buttons
  ```
- `app`: Scrollio's own health: each start and stop with its cause (launch, sleep and
  wake, another user, Pause and a pause that ended by itself, Accessibility access lost
  or back, quit), event taps that
  could not be created (with a line, once, when Input Monitoring is why) or that macOS
  turned off (after a timeout with how long ago the
  main thread last looked at the taps, which is the longest it can have stood still, and
  how much it worked since: about as long, and it was Scrollio's own work; next to
  nothing, and it waited for something, or the Mac gave it no turn), restarts, a display link that runs and
  sends no frames (at most one line every 10 seconds; the wheel then goes on unsmoothed
  until frames come again; after three new links in a row without a frame, one more line,
  and the menu bar and General say "Smooth scrolling has stopped: reopen Scrollio": quit and
  reopen Scrollio), macOS not letting Scrollio post events and letting it again (checked at
  each start and wake, every 5 seconds while Scrollio runs and when the Accessibility
  list changes; without it nothing is smoothed and shortcuts may not reach apps; pause
  or quit Scrollio before you remove it from that list), settings that could not be
  read or written, an app, a file or a script that could not be opened, an address that
  could not be opened and a shortcut that failed or could not be listed (never its name,
  path or address), a held action whose release never came, a scroll key let go at a wheel turn
  without its modifier (its release was not seen), each recording of a button or key: how
  long it took and what it caught ("mouse button 3 (an ordinary button)", "the Logitech
  button Back (code 1006, over HID++)", "a key", never which key, or "nothing"), and a
  mouse button that was pressed and did not arrive, with the names of the apps that can
  have taken it (the one line that names an app that is not Logitech's), each use of the
  Shortcut Ring ("opened
  by" a mouse button, a key or a button over HID++, and "the own ring of the app in
  front" when it was an app's own, never which app; "left open"; then "closed, nothing
  ran" or "closed, ran" with the shortcut's name, or for a key combination or an app
  only what kind of thing it was), each hold of Precise Pointer, at its release
  (`Precise Pointer: held 2.4 s at 30%, the pointer moved 41 pt for 137 pt of the hand`;
  from macOS 27 on also how often the distance of a warp of the pointer was taken out of
  the movement that came after it, `… after 12 of 14 warp(s)`; never where the pointer
  was; "the pointer movement event tap does not run" when the pointer kept its speed
  because of it), each switch of the desktop with a "Switching speed" of Scrollio's own
  (`Desktops: 2 to 3 of 5 in 0.15 s`; `Desktops: the shortcut was pressed (another swipe
  runs)` when it was left to macOS all the same, or "another switch is still going on",
  "none further on, 5 of 5", "macOS does not say which desktops there are"; `Desktops:
  nothing sent (none further on, 5 of 5)`; `Desktops: the slide was put at its end (the
  displays went to sleep)`, or "the screens changed";
  no line while it is left to macOS), each action a gesture runs (`Gestures: up ran
  missionControl`; "asked for" a Logitech action; "sent nothing" and why for an action
  that sent nothing, such as a Spaces action whose shortcut is off in System Settings;
  a key combination only as "a recorded key combination", never its
  keys or its name; ", the button has its own gestures" when the set was the button's,
  ", the app in front has its own gestures" when it was an app's own, never which app),
  one line for each hold whose Volume Up or Volume Down went on after its first step
  (`Gestures: the volume went on with the hand for 840 ms, whole steps 1, quarter steps
  12`), one line for each hold whose Up or Down followed the hand
  ("Up and Down follow the hand too"), written when its last event went out
  (`Gestures: up followed the hand: missionControl, vertical +, began after 48 ms, 37
  updates, furthest 0.82, released at 0.74, 1.9/s: ended, expected to open`: the view by
  its action's name, or "leaving missionControl" (or "leaving showDesktop", "leaving
  appExpose") for the opposite move that puts a view away; the Dock's motion and its sign; the time from the press to the first event; how
  many events went out; the furthest and the last position as a share of the whole
  view, and the hand's speed in whole views a second, all three counted the hand's way
  out; then how it ended: "ended" when the button came up, with "expected to open" or
  "expected to close" when Scrollio expects macOS to finish it, which is what the
  stronger pulse of the mouse goes by; "cancelled" when the hand was back at the start
  or heading back; "cancelled, a flick: ran once" for a quick flick that was let go
  before the view had moved a fifth of the way: the action ran once instead, and its
  own line follows; or "cancelled" with what took it back: no button-up, the mouse went
  away, Scrollio's event taps stopped, the screens changed, the displays went to sleep,
  the desktop in use changed, the Shortcut Ring opened, its swipe had been taken back),
  one line for a direction that could follow the hand and ran once instead, right
  before the line of its action (`Gestures: up did not follow the hand: missionControl,
  the Dock's gesture is off`; the other reasons: "not on this macOS", which is Show
  Desktop or Apps before macOS 27; "the swipe cannot be made on this Mac"; "cannot post
  events"; "the wheel's swipe was running"; "the desktop was being switched", by an action
  with a "Switching speed" of Scrollio's own; and "Mission Control was taken to show", or
  "Show Desktop", or "Apps": the view was showing as far as Scrollio knew, and the same
  move closes it. Such a line names Apps by its action, `appExpose`),
  with "Up and Down follow the hand too" in use, what macOS says about the Dock's views
  and who said it (`Gestures: the Dock says Mission Control is showing`, or "the window
  manager says", and "an app's windows are showing", "the desktop is showing", "its
  view was left"), one line when a view stops counting as showing because of what
  happened around it (`Gestures: appExpose is no longer taken to show (another app came
  to the front, app 2)`: the second app that came to the front in this run of Scrollio,
  never its name; or "a click", "Finder came to the front", "the desktop in use
  changed", "the Dock started"), one when an app is said to come to the front within a
  second of a hold's own motion and the view stays (`Gestures: missionControl is still
  taken to show (an app came to the front right after the hold's own motion, app 2)`),
  and once, after the first holds with that switch on, `Gestures: listening for the
  Dock's views to the Dock and the window manager (the Dock: 4 of 4, the window
  manager: 4 of 4), and for clicks`, or "to nobody (the notifications are not
  available)",
  one line for a swipe of the desktops that was taken back because the screens changed
  or the displays went to sleep (`Gestures: a swipe of the desktops was taken back (the
  screens changed)`; the desktops' swipe writes no other line),
  a line after a change of the settings when the count of apps
  with their own binding for a Logitech button, or of the buttons they take from the
  mouse or give back, is not what the last such line said, and at launch when an app has
  such a binding ("2 app(s) have their own binding for a Logitech button: 1 Logitech
  button(s) taken from the mouse and 0 given back while such an app is in front",
  counted over the list of apps whatever app is in front, never which app; switching
  apps writes no line; a Logitech button that Scrollio has and that is down when the app
  in front changes stays with Scrollio until it is up, but one held while the mouse
  handles it can be taken in the middle of its press: the app's own action may then run
  without a new press, or macOS may not get its release), a line at launch and after a
  change of the settings when the count of Logitech buttons whose hold the mouse tracks
  itself ("Let the mouse track the gesture"), or of the apps whose own bindings or
  gestures change which while they are in front, is not what the last such line said
  ("Gestures: the mouse tracks the hold of 1 Logitech button(s) itself; 1 app(s) change
  which by their own settings while in front", never which app; switching apps writes no line; a button
  that is down keeps its tracking until it is up), at launch which accent colour
  is in effect, at the first Mission Control or Show Desktop whether the Dock is asked for
  them directly or they are sent as key presses (a macOS without the call), a sent
  shortcut that left modifier keys set (once), for "Trackpad-style scrolling (Beta)" whether the wheel's hardware event is
  taken off what an app is sent (once: at launch when the switch is on, in the Scrolling
  pane or for an app; else at the first scroll after you switch it on), and the updater: whether this copy updates itself, one line per check
  with what it found, and one when a version is downloaded and waits for Scrollio to quit:

  ```text
  Accent colour: the app's own (purple)
  Started (the Mac woke up): the event taps and the Logitech sessions run
  Updates: on, automatic checks on, automatic install off, feed at github.com
  Updates: a scheduled check found no newer version
  ```

The log you export from Logitech Diagnostics is more detailed than the `logi` category:
read it before you share it.

# Smooth scrolling


- Five feels (Direct, Quick, Smooth, Glide and Float) set how long the page glides on;
  Speed sets how far one click moves it. A moving preview in the Scrolling pane shows the
  feel, and the way the page moves on this Mac.
- Reverse wheel direction (the wheel only, not the trackpad). A new installation starts
  with the wheel in the classic direction for that Mac: the switch is on when macOS's
  Natural scrolling is on and off when it is off. Settings that exist keep theirs. Reset to
  Defaults brings that direction back.
- Reverse sideways scrolling too, under it (on at first, so the wheel turns round both
  ways as it always did; dimmed while "Reverse wheel direction" is off). Off, "Reverse
  wheel direction" turns the wheel round up and down only, and everything that scrolls
  sideways goes the way macOS turns it: a wheel that tilts, the thumb wheel while it
  scrolls sideways (its own "Reverse direction" turns it round on top, see
  [Thumb wheel](features.md#thumb-wheel)), and the wheel while you hold Scroll sideways.
  It stays as you set it while "Reverse wheel direction" is off, and applies again when
  that comes back on; the Welcome Guide's switch leaves it as it is. An app's Own Settings
  have their own (Apps), and a settings file carries it.
- Under Advanced: an exact glide time, the smallest step, and
  "Trackpad-style scrolling (Beta)": the wheel moves a page the way a trackpad does, and
  the page bounces at its end. Sideways scrolling stays as it is. What it does, and its
  limits: [Trackpad-style scrolling (Beta)](#trackpad-style-scrolling-beta).
- Reverse screen zoom, also under Advanced (off at first): turns round the zoom macOS makes
  while you hold a key and turn the wheel, if you turned that on in System Settings ›
  Accessibility › Zoom ("Use scroll gesture with modifier keys to zoom"). It works with
  whichever key you chose there. Scrolling keeps its direction, and "Reverse wheel
  direction" does not change the zoom, on or off. One switch for all apps: the zoom is the
  screen's. It is for the wheel, and a mouse you leave to macOS keeps its direction. (The
  key "Zoom" below zooms in an app, and this switch does not turn it round.)
- While you hold a key: "Scroll faster" (5 × the distance), "Scroll slower" (a fifth of
  the distance, for fine work), "Scroll sideways", "Zoom" (the wheel zooms, see below)
  and "Pause smoothing" (exact steps, for example to zoom with ⌘). "Scroll slower" and
  "Zoom" have no key until you record one: ⌥, ⇧ and ⌘ are the other three, and ⌃ with the
  wheel is the screen zoom of macOS for those who turned that on (it takes the wheel
  before Scrollio, so ⌃ cannot be a key here then). Held together, "Scroll faster" and
  "Scroll slower" cancel; "Zoom" wins over all of them, also when two rows have the same
  key. A mouse button can hold them too, but a button chosen here still clicks in the app
  when you let go: choose the action under Buttons instead ("Scrolling" in the button's
  menu), and the app gets no click. All but "Zoom" work only while Smooth scrolling is on (an app left to macOS shows none of them, and none works
  there). A page that still glides keeps its direction when you press or let go of
  "Scroll sideways"; the next turn of the wheel ends that glide and goes the new way. In
  an app with its own settings its own keys count, from the first turn of the
  wheel over it, also for a key that is already down (a Logitech button Scrollio catches
  from the mouse keeps what it held at its press). A key that is ⌥, ⇧, ⌘ or ⌃, pressed on
  a keyboard, counts as let go at the first turn of the wheel without it once the
  keyboard says it is up, also when another app (a window switcher) swallowed its
  release. A turn a driver posts (Logi Options+, SteerMouse, USB Overdrive) lets no key
  go; a key another app pressed, a button, another key and fn wait for their own release.
- "Zoom": while you hold its key the wheel does what two fingers on a trackpad do when
  they spread or close: web pages, maps, photos and PDFs zoom smoothly, around the
  pointer. In Safari six slow clicks double the size, and about four undo it, because
  Safari zooms out faster than in (Maps and Photos zoom a little less); a fast turn
  counts for more (not with "High-resolution wheel (Beta)" on, which zooms by small turns
  of the wheel). Neither "Reverse wheel direction" nor macOS's Natural scrolling turns
  the zoom round: the turn itself counts. Speed, Feel and the other keys do not change
  it. It zooms in the app in front, as macOS gives a pinch to no other: over a window
  behind it nothing happens until you click that window. An app that does not know the
  pinch does nothing; many of those zoom with ⌘+ and ⌘−, which the thumb wheel's Zoom
  presses. Preview stops at the actual size of a picture or a PDF; let the wheel rest for
  a moment and turn on. Let go of the key while the wheel still turns, and the rest of
  that turn does nothing, so the page does not run away; after a tenth of a second of
  rest the wheel scrolls. The thumb wheel keeps its own action, and a trackpad or Magic
  Mouse scrolls as always.
- The mouse itself can scroll too: Drag to Scroll (hold a button and move the mouse) and
  Auto Scroll (press its button or key, then move the pointer away from the mark),
  actions for a button or a key ([Buttons and keys](features.md#buttons-and-keys)). They
  work in every app, also with smoothing off and in an app left to macOS, and the
  settings here do not change them. A turn of the wheel ends their glide and Auto Scroll.
- "Reset to Defaults" can be taken back: for a few seconds the button reads "Undo Reset".
- Per app (Apps): on an app's page, "Scrolling in Safari" is Same as Scrolling, Own
  Settings (its own settings, under the pop-up) or Left to macOS (not smoothed, not
  reversed: the wheel as macOS turns it; only the Thumb wheel box shows, since only it
  still acts). "Change scrolling only in these apps" leaves every app not on the list to
  macOS; buttons, gestures and the Shortcut Ring work in every app. "Smooth Scrolling in
  …" in the menu bar menu turns smoothing on or off for the app in front. An app's own settings include the thumb wheel's speed and
  direction (each action's own), its action ([Thumb wheel](features.md#thumb-wheel)), and
  its own "Trackpad-style scrolling" switch. An app's page there also holds the app's own buttons
  ([Buttons and keys](features.md#buttons-and-keys)), its own gestures
  ([Mouse gestures](features.md#mouse-gestures)) and its own
  [Shortcut Ring](features.md#shortcut-ring), if you give it them. While "Change
  scrolling only in these apps" is on, an app added only for those has its scrolling
  changed too, and its page says so.
- Calendar's month view aligns itself to weeks and takes a smoothed wheel badly (a small
  turn barely moves it, a little more runs away). If that bothers you, use "Smooth
  Scrolling in Calendar" in the menu bar menu, or add Calendar in Apps, choose Own
  Settings for it and turn Smooth scrolling off there. Both keep the wheel's direction;
  Left to macOS would also stop reversing the wheel in Calendar, so it would turn the
  other way round there than in every other app. Scrollio adds no app to the list by
  itself (version 1.0.4 added Calendar; an entry it made is yours to keep or remove).
- Trackpads and the Magic Mouse are left alone, and so is a mouse you leave to macOS
  under [Mouse › Mice](features.md#mice). With several displays, the motion is timed to
  the display under the pointer.

## Trackpad-style scrolling (Beta)

Off by default. It needs macOS 27 or later: on an earlier macOS its switch is dimmed, and
the wheel scrolls as with it off.

With it on, a turn of the wheel up or down reaches an app as what a trackpad would send
for it: a short touch, and then the glide that follows when the fingers let go. The app
does the rest by itself, as with a trackpad: the page glides out, and it bounces softly
when it reaches its end.

- **How far** a page goes is still the wheel's: Speed, Smallest step, "Scroll faster" and
  "Scroll slower" count as always. The one limit is a wheel that spins freely: the page
  goes no faster than after a hard flick on a trackpad (14,000 pixels a second), and what
  the wheel asks for beyond that is dropped.
- **How it glides** is macOS's own. Feel and Glide time do not count for a scroll up or
  down while the switch is on; they still count for sideways scrolling.
- **It is the same in every app** but the few named below. (Up to version 1.2.1 there were
  two forms, with a switch each: "In browsers" and "In Mac apps". Both are gone, and the
  one switch stands for all apps. An app with its own settings under Apps has its own.)
- **Nothing of an app is read for it.** Up to version 1.2.1 Scrollio looked for the scroll
  bar under the pointer to find a page's end; the app knows its own end.

A few details of what is sent. The touch lets go shortly after the last click (50 to 150
thousandths of a second, by how fast the wheel turns), or after 1,500 to 2,200 pixels under
a wheel that keeps turning, at the speed from which macOS's glide ends where the wheel asked
the page to go (one click short at most, when the wheel stops just after the touch let go).
When the wheel turns on while the page glides, the next touch takes hold of it, as long as
the push of the wheel has not gone 1,500 pixels: as far as a flick of the fingers goes. Past
that (a free-spinning wheel gets there in a fifth of a second and turns on for a second or
more) the rest goes out as plain scrolling, at the wheel's speed: in the middle of a page
that looks the same, and a page at its end stays there instead of bouncing again and again.
A new push begins with a touch again: when the wheel turns back, or after a pause. A pause
is an interval of more than a fifth of a second, or one of more than 110 thousandths that is
also twice as long as the one before: a free wheel that runs down makes longer and longer
intervals, and is one push all the same. Every event has a time and a line count of its own,
and none carries the wheel's hardware event (with that on a glide, a web view would replace
the glide by one of its own; taking it off works from macOS 27 on).

What stays as it is with the switch off:

- **Scrolling sideways** (with Shift, "Scroll sideways" or the thumb wheel), in every app.
  In a trackpad's form a sideways scroll is a swipe, and apps go back or forward a page
  on it, or switch tabs.
- **Maps, Find My, Calendar, iPhone Mirroring, Blender and the Godot editor.** By what
  people who use other mouse tools report, they do something else with a trackpad's
  scroll than with a wheel's (the wheel pans a map where it zoomed, or orbits a 3D view),
  or do not scroll as they should. Neither does their own switch change anything when you
  give one of them its own settings under Apps.

Its limits:

- An app that tells a mouse from a trackpad by these events takes the wheel for a
  trackpad. In some 3D and design apps the wheel may then pan where it used to zoom. The
  ones Scrollio knows by name are left alone (above); Autodesk Fusion and Rhino are
  reported to be such apps too, and are not known by name. A game made with Godot is not
  left alone either: by Godot's code a game that listens for the wheel's steps gets none
  from a trackpad's scroll. Turn it off for such an app under Apps.
- An app keeps a touch and its glide on the view they began on. At the end of an inner
  view (a chat, a text box) the page around it takes over with the next touch, not at
  once, or with the plain rest of a long push. When the pointer has moved more than 30
  points, the scroll goes on where it is: the same push in plain events, the next one with a
  touch.
- A scroll is either up-down or sideways: turning the other wheel while a scroll still
  glides ends that scroll at once, and what it had left is dropped. Pressing "Scroll
  sideways" during an up-down glide ends it too; a sideways one goes on to its end when
  you let go. A sideways list does not bounce.
- A device whose turns go both ways at once (a trackball, a wheel that tilts as it
  turns) keeps the kind of scroll it began with until the other direction leads two to
  one.
- A page that comes to its end in the plain rest of a long push stops there without a
  bounce.
- When something ends a scroll in the middle (a click, a finger on the trackpad, the
  wheel going on over another app, Pause), Scrollio sends what a trackpad sends when two
  fingers tap it: that stops an app that would glide on by itself.

What it was measured on (macOS 27.3, scripted wheels, the page's place read on every
frame): AppKit scroll views, tables and text, SwiftUI's scroll view and list, a web view,
Brave and Firefox. Each stopped within a few pixels of what was sent, and a scroll ended
from outside stood still at once. The bounce was measured in the scroll view and in the
web view. Safari draws its pages with the same engine as the web view; it was not measured
itself, nor were other browsers and apps.

If one app scrolls oddly with it, give that app its own settings under Apps and turn it
off there.

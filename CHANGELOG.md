# Changelog

What changed in each released version of Scrollio, newest first.

The part under a version's heading is what the update window shows to people who have an
older version, and what the GitHub release says: `scripts/release.sh` reads it. So write
it for the people who use the app, and give the version its part before you tag it.
`## Unreleased` collects what the next version brings; it becomes that version's part
(the heading gets the version) before the tag.

## 1.4.3

**Your shortcuts keep your names:** keys you record are no longer turned into an action of Finder.

### Fixed

- **Recorded shortcuts stay what you press.** ⇧⌘G for Ungroup in Figma became "Go to Folder", and
  ⌥⌘H "Hide Others", without room for a name or an icon. Now they stay your keys, in the Shortcut
  Ring, Buttons and Gestures, and you can name them. Shortcuts that are the same in every app,
  such as ⌘C, still show as Copy. If one of yours was changed before, record it again.

## 1.4.2

**Finder listens to your mouse:** the thumb wheel scrolls its columns, and Back and Forward work.

### Fixed

- **Sideways in Finder's columns:** the thumb wheel, or the wheel with Scroll sideways, did
  nothing in Finder while its window showed columns.
- **Back and Forward in Finder:** the two mouse buttons go back and forward there too while they
  are on "Default". Before, each needed an action first.

## 1.4.1

**The Shortcut Ring, made your own:** edit it right on the ring, give it colors and your own
pictures, and bring your rings over from Logi Options+.

You have 1.4.0 already? New here is the larger mouse, under Fixed.

### New

- **Edit on the ring:** click a shortcut and its settings open beside it, or drag it to another
  place. The names stand around the ring. It is the same under Shortcut Ring and for an app
  under Apps.

  ![The Shortcut Ring in Settings, with the names around it and the row of colors](assets/releases/1.4.0/ring.png)

- **Colors:** one for the whole ring, a different one for each shortcut, or any color you like.
  An app's own ring can have its own.
- **About 100 more icons** for your shortcuts, many for design, photo and video, and a search
  through about 2,000 more.
- **Your own picture as an icon:** a PNG, JPEG, HEIC, SVG or PDF. Scrollio keeps a small copy, so
  it stays when the file is gone.
- **Rings from Logi Options+:** the import in General and in the Welcome Guide now brings your
  Actions Rings too, also those of single apps. You see each ring first and choose which ones come
  over. A ring you set up in Scrollio stays, unless you select the other one.

  ![Welcome Guide, "Coming from Logi Options+?", with three rings it found](assets/releases/1.4.0/logi-options.png)

- **Keys, name and icon in one window** in Buttons and Gestures: a small pencil beside a recorded
  shortcut opens it.
- **An app that uses the settings from Shortcut Ring** shows that ring on its page too.
- **A settings file** can be up to 16 MB, with room for pictures. Older versions take up to 2 MB.

### Fixed

- **The mouse beside "Button or key"** in Shortcut Ring is three times as large, so you see at a
  glance which button opens the ring. In dark mode the small mice in Buttons are easier to see
  too.
- **The shortcut you point at** grows and turns gray, as it did on macOS 26 before 1.3.0,
  instead of taking the accent color. For a colored ring, choose a color.

## 1.4.0

**The Shortcut Ring, made your own.** Everything new in this version is listed under 1.4.1, which
followed a few hours later with a larger mouse in Shortcut Ring.

## 1.3.2

**Volume follows your hand in gestures:** keep the button down and move on, and it
changes until you let go.

### New

- **Volume Up and Volume Down in Gestures** go on with your hand while you hold the button, in
  small steps when you move slowly. Move back and the volume goes back, let go and it stays.
  Before, each hold was one step. A quick flick still makes one step.

## 1.3.1

**An MX Master 3 over Bluetooth gets everything Scrollio has for it:** it was taken for a
keyboard.

### Fixed

- **MX Master 3 over Bluetooth:** Scrollio shows its battery and its settings, and the button
  behind the wheel and the thumb button can have an action. It looked like a plain mouse
  before, and the thumb button was recorded as ⌘Tab. (If you have that ⌘Tab in Buttons, remove
  it.) The same goes for other Logitech mice that tell your Mac they are a keyboard too, such
  as the M720.
- **A Logitech keyboard over Bluetooth,** such as MX Keys, is no longer listed as a mouse.
- **"Switch to Computer 2"** and the other Logitech actions no longer reach a keyboard when no
  mouse is there.
- **A mouse that takes the place of a keyboard** on a Logitech receiver works right away.

## 1.3.0

**Scrollio speaks your language:** it now comes in 15 languages, its shortcuts fit your
keyboard, and desktops can switch faster.

### New

- **Fourteen more languages:** German, French, Spanish, Italian, Portuguese (Brazil), Dutch,
  Polish, Russian, Turkish, Slovenian, Japanese, Korean and Chinese (Simplified and
  Traditional). Scrollio uses the language of your Mac. To choose another one, open System
  Settings › General › Language & Region › Applications. If a word reads wrong, tell us on
  GitHub.

  ![Scrollio's greeting in its fourteen new languages](assets/releases/1.3.0/languages.png)

- **Desktops can switch faster.** Choose Fast, Faster or Instant in Gestures › Desktops ›
  Switching speed, and you can click on the new desktop right away. It is for the actions
  Desktop on the Left and Desktop on the Right and for the thumb wheel. The shortcuts and
  swipes of macOS stay as they are.

  ![Gestures, "Desktops": Switching speed is on Faster](assets/releases/1.3.0/switching-speed.png)

### Fixed

- **Back and Forward work in Finder,** System Settings, Preview and Dictionary, and Back also
  in Music, TV, Books and Font Book. Scrollio presses the keys of the app's own menu there,
  such as ⌘[ on a US keyboard and ⌘Ö on a German one. (On macOS 14 with a US keyboard only.)
- **Next Window** works on many more keyboards. Where yours has no key for it, it works in
  apps with "Cycle Through Windows" in their Window menu, such as Finder and Terminal.
- **Zoom with the thumb wheel** works on Czech, Slovak, Swiss, Hungarian, Turkish and Polish
  QWERTZ keyboards. On some of them it pressed ⌘1 or even Cut.
- **Spotlight, the screenshots, Next Window, Fill Screen, Center Window and Return to Previous
  Size** use the keys you gave them in System Settings › Keyboard › Keyboard Shortcuts.
- **Suggested rings have fewer empty places on keyboards other than US:** Back and Forward in
  Finder and Slack, Back in Music, and zoom in Notes, TextEdit, Pages, Numbers and Keynote. Zooming in
  works in Preview, Photos, Freeform, Terminal and Messages on Swiss and some other keyboards.
  For a ring you already have, click "Use Suggested Shortcuts" in Apps › the app › Shortcut
  Ring. It fills all eight places again.
- **Select All, Undo and the other shortcuts** press the right keys when you type Hebrew or
  Thai and your other keyboard is not a US one.
- **Keys brought over from Logi Options+** are the ones it pressed on your keyboard. If one
  came over wrong, import again.
- **The place you point at in the Shortcut Ring** now stands out in color. On macOS 26 and
  later it was a pale gray.

  ![The open Shortcut Ring, pointing at Copy](assets/releases/1.3.0/shortcut-ring.png)

- **Less memory after you close Settings.** Scrollio kept much of what the window had shown.
- Forward Delete, Help and the extra keys of Japanese keyboards show what is printed on them,
  not a number.

## 1.2.3

**More from the wheel and every button:** zoom with a key and the wheel, give each button
gestures of its own, and bring your settings over from Logi Options+.

### New

- **Zoom.** Hold a key and turn the wheel: web pages, maps, photos and PDFs zoom smoothly
  around the pointer. Choose the key in Scrolling under "While you hold a key". For a mouse
  button, choose Zoom in its menu under Buttons, in the group Scrolling.

  ![Scrolling, "While you hold a key": Zoom with the key ⌥](assets/releases/1.2.3/zoom.png)

- **Each button can have its own gestures.** With two buttons for gestures, one can move
  windows and the other switch desktops. Under Buttons, give a button Gesture Navigation,
  then choose "Own Gestures…" in the same menu. It works for one app too.

  ![The gestures of the Back button: Fill Screen, Minimize Window, Left Half and Right Half](assets/releases/1.2.3/own-gestures.png)

- **Smart Zoom.** A button, a key, a gesture or the Shortcut Ring can zoom in on what is
  under the pointer, and out again the next time, as a double-tap with two fingers does on
  a trackpad. Choose it under Navigation. It works in apps that know it, such as Safari,
  Chrome and Preview.

  ![Buttons: Smart Zoom on the middle button](assets/releases/1.2.3/smart-zoom.png)

- **Coming from Logi Options+?** General › Settings from Logi Options+ brings over your
  buttons, gestures, thumb wheel, app settings, pointer speed and SmartShift. It shows
  everything first, and Restore… takes you back. The Welcome Guide offers it too.

  ![Welcome Guide, "Coming from Logi Options+?": Import…](assets/releases/1.2.3/welcome-guide.png)

  ![What comes over from Logi Options+, shown before anything changes](assets/releases/1.2.3/logi-options.png)

- **High-resolution wheel (Beta).** On Logitech mice that have it, the page can follow
  small turns of the wheel, not only whole clicks. One click still scrolls as far. Turn it
  on in Mouse › Scroll wheel.

  ![Mouse, "Scroll wheel": High-resolution wheel (Beta) is on](assets/releases/1.2.3/high-resolution-wheel.png)

- **Reverse screen zoom.** Scrolling › Advanced can turn round the zoom macOS makes while
  you hold a key and turn the wheel. Scrolling keeps its direction.

  ![Scrolling, "Advanced": Reverse screen zoom is on](assets/releases/1.2.3/reverse-screen-zoom.png)

- **MX Master 2S.** Its buttons are listed in Buttons in the order they sit on the mouse,
  each with its action or "Default", next to a drawing of that mouse. You no longer have
  to record them first.

  ![Buttons with an MX Master 2S: its drawing and its six buttons](assets/releases/1.2.3/mx-master-2s.png)

- **Install Scrollio with Homebrew** on a new Mac:
  `brew install --cask scorpio3310/tap/scrollio`. The Scrollio you have goes on updating
  itself, and you need not do anything.

### Fixed

- **Scrollio says when Input Monitoring is off for it.** Keys then did nothing and a
  Logitech mouse was not recognized, while General showed "Allowed". General, Mouse,
  Buttons and the Welcome Guide now tell you, with the way to the switch.
- **A button that another app takes is no longer met with silence.** Press "+" and then a
  button that another mouse app keeps for itself, and Scrollio says so, with the app's
  name when it can tell.
- **Scrollio tells you sooner that Logi Options+ still runs,** also after you quit it.
  Buttons and Mouse no longer wait until the mouse is recognized, and they say how to stop
  it. When no button arrives, "+" names the app too.
- **Back and Forward on a Logitech mouse** run their action also when the mouse still
  sent them to another app, such as Logi Options+. Before, such a button could do nothing.
- **Scroll actions on a button last while you hold it.** Scroll Faster and the others on
  the middle, Back or Forward button stopped at the first turn of the wheel.
- **Let go of Scroll sideways while the page still glides,** and it goes on sideways. The
  rest of the way went up or down.
- **Back Button and Forward Button in the Shortcut Ring** reach the app under the pointer.
  Their click got lost.

## 1.2.2

**Your mouse wheel can scroll like a trackpad:** pages glide on and bounce softly at
their end.

### New

- **Trackpad-style scrolling is rebuilt (Beta).** Turn it on in Scrolling › Advanced. It
  works in browsers and in most Mac apps, and needs macOS 27 or later.
- **One switch instead of two.** "In browsers" and "In Mac apps" are now one. If you used
  only one of them, check that the switch is the way you want it.

### Fixed

- **A page glides on when the pointer leaves it.** With Trackpad-style scrolling it used
  to stop.

## 1.2.1

**Settings for one app stay with it:** an app that moves to a new folder with every
update, such as Autodesk Fusion, keeps its scrolling, buttons, gestures and ring.

### Fixed

- **Apps that move with an update keep their settings.** Scrollio now recognizes an app
  on your list wherever an update puts it. If an app's settings were lost before and do
  not come back by themselves, add it once more under Apps and remove the old entry.
- **Smooth Scrolling in …** in the menu no longer adds such an app a second time.
- **Autodesk Fusion chosen in Finder** works too. What Finder shows only starts the real
  app, so the settings never reached it.
- **A second copy of an app** with the same file name, such as another Unity version, uses
  the settings of the one on your list. For its own, add it with "Choose in Finder…".

## 1.2.0

**More from every button:** a click, a double click and a hold of one button can each
do something else; scroll with the mouse itself, slow the pointer down, play music, move
windows, open a web page or run a shortcut.

### New

- **Click, Double Click and Hold.** Any mouse button but the left and right can do one
  thing on a click, another on a double click and a third while you hold it. Choose at
  the end of its row's menu, in Buttons and for one app under Apps. With a double click
  set, a single click waits for the double-click time of macOS.
- **Drag to Scroll.** Hold a button or key and move the mouse: the page follows your
  hand, up and down and sideways. Let go during a quick move and it glides on.
- **Auto Scroll.** Press a button or key, then move the pointer away from the mark it
  leaves: the farther you go, the faster the page scrolls. A click or Esc stops it.
- **Precise Pointer.** Hold a button or key and the pointer slows down, for small
  targets. Set its speed under Mouse.
- **Open Web Address… and Run Shortcut.** A button, a key or a place of the Shortcut
  Ring can open a web page or another app's address (mailto:, obsidian://), or run one
  of your shortcuts from the Shortcuts app.
- **Media and brightness:** Play/Pause, Next and Previous Track, Volume Up, Volume Down,
  Mute, Brightness Up and Brightness Down.
- **Move & Resize** a window: Left, Right, Top or Bottom Half, Fill Screen, Center
  Window and Return to Previous Size, on macOS 15 and later. Also Enter or Exit Full
  Screen, Notification Center and Control Center.
- **Reverse sideways scrolling too:** a switch of its own under Scrolling, for a wheel
  that tilts, the thumb wheel and Scroll sideways.
- **Mice:** under Mouse, leave a mouse to macOS. Scrollio then leaves its scrolling and
  its buttons alone, and Logi Options+ can have it.
- **Another Logitech app running** (Logi Options+, G HUB) is named under Mouse and
  Buttons: it takes over the same buttons and settings.
- **An update that waits** for Scrollio to quit is named in the menu and in General, and
  you can restart into it there.

### Fixed

- **The page glides on when you touch the other wheel.** A tick of the thumb wheel, or a
  tilt, used to cut off the scroll that was still running (with Trackpad-style scrolling
  on, it still does).
- **Scroll sideways** works right after a sideways scroll; the page went up and down.
- **An app's own keys under "While you hold a key"** work from the first turn of the
  wheel in that app, and letting go of another key no longer ends them.
- **A Logitech mouse on a receiver keeps its extra buttons** when the receiver was busy
  while the mouse connected.
- **Two Logitech mice:** on one receiver, the second takes over settings, battery and
  haptics when the first is switched off. A Logitech action run by a gesture goes to the
  mouse whose button you pressed last.
- **Recorded keys on a button** no longer leave ⌘, ⌥, ⌃ or ⇧ pressed when you let go. With
  two buttons that each hold one of them, letting go of one keeps the other.
- **An app, file or script that is stuck opening** no longer holds up the others.
- **A click on a notice** no longer keeps all later ones at that spot. A double-click puts
  them back to their usual place. With Reduce Motion on they do not slide.
- **The Shortcut Ring** shows an app's new icon and name after the app was updated or
  moved.
- **A damaged settings file** can no longer freeze Scrollio with an impossibly long path,
  and one unreadable gesture setting no longer resets the others.
- **Pause For** that runs out while your Mac goes to sleep waits for it to wake up.

## 1.1.4

**Ready for macOS 27.3:** Scrollio names its permission the way macOS 27.3 does and no
longer looks ready when it is allowed for some apps only.

### New

- **macOS 27.3's words and steps**: the Welcome Guide, the menu and General call the
  permission "System & App Protection Override", as macOS 27.3 does, and lead through
  it: + below the list, Override System Protections (not Choose Apps), the warnings,
  your password.

### Fixed

- **"Choose Apps" no longer looks like a working Scrollio** on macOS 27.3. Allowed for
  some apps only, Scrollio smoothed nothing and its buttons did nothing, while the
  Welcome Guide said it was ready. It now says "Not allowed for all apps" and how to
  give it full access, and starts as soon as you do.
- **Smooth from the moment all apps are allowed**: after starting with some apps only,
  Scrollio could stay unsmoothed until it was opened again.

## 1.1.3

**The opposite move closes what is open:** with Mission Control, Show Desktop or Apps
showing, the other direction puts it away with your hand instead of opening its own
view on top.

### Fixed

- **Down no longer opens Apps over Mission Control**, and Up no longer opens Mission
  Control over Apps: with "Up and Down follow the hand too", the direction opposite to
  the one that opened a view closes it with your hand, like the trackpad's opposite
  gesture. A quick flick that way closes it in one go.
- **A view opened in one go counts too**: after a quick flick or a click of the gesture
  button opened it, the opposite move closes it. Until now Scrollio only knew of a view
  it had opened with your hand, and forgot it too easily.
- **After a click closed a view, the next move is its own again.** A click on a window
  or on the desktop leaves Mission Control, and a click beside the panel leaves Apps;
  the move after it no longer tries to close a view that is gone. Esc is not noticed
  yet: after it the next opposite move does nothing, or shows the desktop, once.

## 1.1.2

**Up and Down follow the hand too:** Mission Control, Show Desktop and Apps can open with
your hand, like on a trackpad.

### New

- **"Up and Down follow the hand too"**, a switch in Gestures for "Follow the hand", off
  until you turn it on. An Up or Down direction set to Mission Control, Show Desktop or
  Apps opens it with your hand instead of running once.
- **Let go and macOS finishes it** or puts it back, from how far it is and how fast your
  hand was moving. A quick flick opens it at once, as before. "Swipe speed" sets how far
  your hand goes for the whole view.
- **Mission Control** follows on every macOS that has "Follow the hand", **Show Desktop
  and Apps** on macOS 27 and later; before that they run once. So does a direction whose
  trackpad gesture is off in System Settings › Trackpad › More Gestures (Scrollio reads
  those switches and never changes them). *Tried on macOS 27 only.*
- **The same move again closes** a view you just opened with your hand; while Mission
  Control is showing, the opposite move puts it away with your hand.
- **The rows say what follows** ("Mission Control follows the hand"), and the line under
  the switch names what opens with your hand on this Mac. Safari › Gestures has the same
  switch for the app's own gestures.
- **Show Desktop has a picture** in Gestures, and the picture shows a view opening with
  your hand.
- **Scrollio cannot see what macOS is showing.** After you close a view another way (Esc,
  a click, the trackpad), the next move may open it at once or do nothing, and closing a
  view may take the same move twice. A quick flick opens or closes it in one go.

### Fixed

- **A swipe between desktops** goes back when a display is connected or removed or the
  displays go to sleep, instead of staying half-way.
- **The picture in Gestures** draws Mission Control and Apps as the Mac shows them:
  Mission Control without the menu bar, with the names of the desktops along the top
  edge; Apps as a panel over the windows on macOS 26 and later.

## 1.1.1

**Recovers by itself:** the wheel never goes quiet, hold keys and Logitech buttons don't
get stuck, and Scrollio says when macOS stops it.

### New

- **"Check for Updates…" is always in the Scrollio menu**, under About Scrollio. Where a
  copy can't update itself (for example when it runs from the disk image), it opens
  General › Updates, which says why.

### Fixed

- **The wheel no longer goes quiet** when macOS stops drawing frames for smooth scrolling:
  after a tenth of a second it scrolls unsmoothed, and smooth scrolling comes back by
  itself. A display that is slow to start (24–30 Hz, a busy Mac) gives one hiccup at most.
- **When no display sends frames at all**, the menu bar and General say "Smooth scrolling
  is off: no display frames"; quitting and reopening Scrollio brings it back.
- **When macOS does not let Scrollio send events**, the menu bar, General and the Welcome
  Guide say "Scrollio can't send events to apps": scrolling isn't smoothed, and buttons,
  gestures and the Shortcut Ring may not work. General shows what to do; the wheel keeps
  scrolling, unsmoothed.
- **A hold key on ⌥, ⇧, ⌘ or ⌃** no longer stays held when another app swallows its
  release: the next turn of the wheel lets it go once the keyboard says the key is up. A
  key that another app holds down waits for its own release.
- **"Scroll faster" and "Scroll slower" on the two ⌥ keys:** letting go of one while the
  other is down lets it go at once.
- **A flick whose display stalls** no longer glides on seconds later.
- **With Scroll sideways on a key other than ⇧**, a turn that goes through unsmoothed
  follows "Reverse wheel direction" too.
- **A Logitech button the mouse did not take** is asked for again the next time Scrollio
  checks the buttons (Settings opens, the mouse connects) and once more a few seconds
  later, instead of "Logi Options+ keeps taking this button over".

## 1.1.0

**Every app gets its own:** buttons, gestures and a Shortcut Ring for each app, with
suggested shortcuts for 100 of them.

### New

- **Buttons for each app.** In Apps, give any button, or the thumb wheel, something else to
  do in one app; every other button does what Buttons says.
- **Gestures and a Shortcut Ring for each app.** Safari › Gestures and Safari › Shortcut
  Ring give the app its own directions and its own eight shortcuts.
- **Suggested shortcuts for 100 apps.** Turn off "Use settings from Shortcut Ring" for Figma,
  Photoshop, Safari, Word, Discord, Zed and many more, and the app's ring starts with its
  most used shortcuts. They follow your keyboard layout.
- **Name your shortcuts.** A key combination you record can have a name and an icon. A
  gesture direction can send one too.
- **Scrolling in an app is one choice:** Same as Scrolling, Own Settings or Left to macOS.
- **Choose the button where you use it.** Gestures and Shortcut Ring list your mouse's
  buttons, record one in place and draw it on your mouse.
- **Edit the ring where you see it.** Click a place in the ring's drawing to set it; a
  secondary click swaps two places or clears one.
- **Thumb wheel.** Each action has its own Speed and "Reverse direction"; your one speed
  stays every action's until you move a slider. Switch Desktops can follow the wheel like
  a trackpad swipe: a long roll moves several desktops, each sliding in before the next.
- **Pause For** 15 minutes or an hour, in the menu bar: Scrollio starts again by itself.
- **The menu bar menu says when Scrollio is not working**, with the way out under it;
  General says the same. "Settings for Safari…" opens the page of the app you are in.
- **Undo.** Edit › Undo takes back a changed action, name or icon in Buttons, Gestures and
  Shortcut Ring, and shows where.
- **"Default" says what the button does:** "Default (Back)", "Default (Switch Wheel Mode)".
  Menus tick the action in use.
- **See which apps differ.** Scrolling, Buttons, Gestures and Shortcut Ring end with a line
  such as "Different in Safari and Figma"; click a name to go there.
- **A View menu.** ⌘1 to ⌘7 open Scrolling, Buttons, Gestures, Shortcut Ring, Mouse, Apps
  and General; ⌘[ and ⌘] go back and forward.
- **Mouse starts with your mouse;** "All mice (macOS)" comes last. Restore… in General
  lists the kept settings by date.
- **A new installation** starts the wheel in the classic direction, with Natural scrolling
  on or off. Your settings keep theirs.
- **The settings file holds all of this.** Going back to 1.0.5 drops names, icons and an
  app's own gestures, ring and thumb wheel: export your settings first.

### Fixed

- **Switch Desktops on the thumb wheel** moves a desktop every few notches and goes on when
  you take the wheel again; a stray tick or two does nothing, and Back and Forward takes a
  hard flick as one page.
- **A click while you hold the ring's button** runs the lit shortcut and no longer reaches
  the app under the ring.
- **Middle, Back and Forward of a Logitech mouse** set up on its receiver work over
  Bluetooth too.
- **The screen no longer goes a shade darker** while the Shortcut Ring is open.
- **A Logitech button with a modifier key** (⌥ + the mode shift button) runs its own
  action, no longer the plain button's (SmartShift); and a button kept for such a shortcut
  (⌘ + Back) still works when pressed alone.
- **Safari added with "Choose in Finder…"** now gets its own settings.
- **"Freeze pointer during a gesture"** reads on, dimmed, while the mouse itself keeps the
  pointer still.

## 1.0.5

**The Shortcut Ring arrives:** eight shortcuts around your pointer, one button away.

### New

- **Shortcut Ring.** Hold a button and a ring of eight shortcuts opens around the pointer.
  Move towards one and let go, or press once and click.
- **Any button opens it:** a mouse button, a Logitech button such as the MX Master 4's
  thumb panel, or a key combination. Set it up in the new Shortcut Ring pane.
- **Each place is yours:** a listed shortcut, a key combination you record, or an app or
  a file to open.
- **Liquid Glass** on macOS 26 and later.
- **MX Anywhere 3 / 3S and MX Vertical** have their own drawings and button lists in
  Settings. *Not yet tried on the mice themselves.*
- **Reset to Defaults** in Shortcut Ring and Gestures, with a few seconds to undo.

### Fixed

- **Mission Control and Show Desktop** no longer stop working after a while.
- **Mice on a Logitech receiver** are found when they connect after Scrollio has started.
- **Calendar** is no longer added to your list of apps. If 1.0.4 added it, remove it in
  Settings › Apps; it stays away.
- Sidebar symbols in Settings are centred.

## 1.0.4

- **The MX Master 4 is drawn as it is.** Its picture in Settings is redrawn from above,
  and has a second view from the thumb side: the thumb wheel on top, Forward and Back in a
  row under it, the gesture button in front of them and the thumb panel beneath. The
  picture turns to that side when you point at one of those in Buttons or Mouse, and for
  the hold in Gestures, and the rows' small pictures show the same side.
- **So is the MX Master 3** (3S, 3 for Mac): redrawn from above, with the same second
  view from the thumb side: the thumb wheel on top, Forward and Back in a row under it,
  and the thumb rest beneath. Its gesture button is the thumb rest itself, pressed
  down: it lights from above, in the middle of the wing.
- **Scroll slower**: a fourth key under Scrolling › While you hold a key, for fine work.
  While you hold it the wheel moves the page a fifth as far, as smoothly as ever. It has
  no key until you record one (⌥, ⇧ and ⌘ belong to the other three); a mouse button can
  hold it too ("Scroll Slower" in the Buttons pane), and an app with its own scroll
  settings has its own key.
- **Calendar is no longer smoothed** unless you say so. Its month view aligns itself to
  weeks and took a smoothed wheel badly: a small turn barely moved it and a little more
  ran away. If you update, Calendar appears once in Settings › Apps as an app with its
  own settings and Smooth scrolling off; the wheel's direction stays as it is. To have it
  as before, turn "Use settings from Scrolling" on for it or remove it from the list:
  Scrollio does not add it again. Nothing changes if Calendar is on your list already, or
  while "Change scrolling only in these apps" is on.
- Settings › Apps: an app's own page has a back button in the title bar, beside the
  app's name, as in System Settings. The "‹ Apps" link at the top of the page is gone.

## 1.0.3

- **About Scrollio** now opens the About window every Mac app has: the icon, the version,
  what Scrollio is, where it lives and the copyright. Before, it opened Settings on
  General; the same lines are still on top of General.

## 1.0.2

- **Trackpad-style scrolling is now Experimental** (it was Beta) and says where it works.
  While it is on, two switches show under it: "In browsers" (on) and "In Mac apps" (off
  until you turn it on). It is right in browsers and in Finder and uneven elsewhere: in
  some apps scrolling can stutter, stop short or not bounce. If you had it on in 1.0.1,
  Mac apps now scroll as without it until you turn "In Mac apps" on.
- In browsers: Safari now bounces at the ends of a page as Chrome does (macOS 27 and
  later; on older systems Safari stays as it was). Firefox and the apps built on its
  engine get the same (new and less tried). In Dia and Arc the sidebar of tabs scrolls
  its whole way again.
- In Mac apps: a list or a document bounces at its end as it does under a trackpad,
  instead of staying stretched while the wheel turns. For that Scrollio reads, through
  the Accessibility access it already has, the position of the scroll bar or of the
  content under the pointer, and nothing else. Where it can read neither, the app scrolls
  as without the switch. Good in Finder; uneven in some apps (Messages).
- With it on, scrolling sideways (Shift, "Scroll sideways", the thumb wheel) stays as it
  is without it, and Maps, Find My, Calendar, iPhone Mirroring, Blender and the Godot
  editor are left alone, so that the wheel keeps doing there what a wheel does.
- "You're up to date!" and a failed check are now the alert every Mac app shows. The
  window of an update you asked for opens where you are, also over a full-screen app. An
  update that the daily check finds no longer opens a window by itself: Scrollio shows
  its Dock icon with a badge, and the window when you come to it.
- On macOS 26 the line between the sidebar and the settings in the Settings window is
  gone.
- The purple of the app's switches, selection and buttons is a little darker.
- A new install starts at Speed 6.5, a tick of the slider (it was 6.3). If you never
  changed a scroll setting, a click now goes 3 % further; set Speed to 6.3 to have it as
  before.
- Mouse › Pointer speed: the slider has a step every 200 DPI from 400 to 4000.
- The settings file carries the two new switches.
- The disk image opens as a window that shows what to do: Scrollio's icon, an arrow and
  the Applications folder.

## 1.0.1

- **Scrollio updates itself.** If you allow it, Scrollio asks GitHub once a day whether
  there is a newer version, shows what is new and installs it. General has the two
  switches and "Check Now"; "Check for Updates…" is in the menu bar menu and in the
  Scrollio menu.
- An update is installed only when it carries the author's signature; a download that
  does not is never opened.
- This is the first version that can update itself: from 1.0.0, download this one by hand.
- **Your settings in a file.** General › Settings file: "Export…" saves all your
  settings to one file, and "Import…" loads them from one, on this Mac or on another.
- Before an import Scrollio shows what the file holds, with everything its buttons,
  keys and gestures would do and every app, file or script they would open or run, and
  asks. Your settings from before each import are kept, the last five: "Restore…"
  brings one back.
- "Let Scrollio manage this mouse" and "Open at login" are not in a file: they stay as
  they are on each Mac.
- On macOS 26 and later the sidebar of the Settings window is grey again, not white.

## 1.0.0

First public release: smooth, trackpad-like scrolling for any mouse, actions for mouse
buttons and keys, mouse gestures, thumb wheel actions, and settings for Logitech MX mice.

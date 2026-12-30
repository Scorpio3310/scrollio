# Buttons, gestures, the Shortcut Ring, the thumb wheel and the rest

What each part of Scrollio does, beyond scrolling. Scrolling itself, with
Trackpad-style scrolling (Beta), is in [scrolling.md](scrolling.md).

## Buttons and keys

- The actions: a system shortcut (Mission Control and Spaces, apps and windows, Move &
  Resize, editing, Finder, system, media, display, screenshots, navigation and more), a
  keyboard shortcut you record, a modifier key, another mouse button, one of the scroll
  keys, Drag to Scroll, Auto Scroll, Precise Pointer, Gesture Navigation, the
  [Shortcut Ring](#shortcut-ring), opening an app, a file or a script, opening a web
  address, or running a shortcut of the Shortcuts app.
- Some of the listed actions do what a key of an Apple keyboard, a menu of macOS or a
  trackpad does, and work where that does:
  - Media (Play/Pause, Previous Track, Next Track, Mute, Volume Down, Volume Up) presses
    the media and volume keys of an Apple keyboard: the app that plays answers as it does
    to the keys (Music, a video in a browser, Spotify), and the volume changes with its
    picture on screen. Previous Track and Next Track are the keys ⏪ and ⏩ (F7 and F9): a
    press goes back or on by one track.
  - Display (Brightness Down, Brightness Up) presses the brightness keys: they change the
    built-in display of a MacBook or an iMac; an external display, Apple's own among
    them, may not answer.
  - Move & Resize (Fill Screen, Center Window, Left Half, Right Half, Top Half, Bottom
    Half, Return to Previous Size) runs the items of Window › Move & Resize in the app in
    front. Fill Screen, Center Window and Return to Previous Size send the items' own keys
    (🌐⌃F, 🌐⌃C, 🌐⌃R, or yours from Keyboard Shortcuts › Windows): an app without the menu (some that draw their own) does nothing
    with them, and keys you gave those items in System Settings › Keyboard › Keyboard
    Shortcuts › App Shortcuts take their place. macOS takes no sent 🌐⌃ arrow for the
    halves, so a half presses its menu item itself, through Accessibility: the item is
    found by its key (⌃ and the arrow, with the other three beside it), not by its name,
    so it works in every language. In an app that has no such item (or whose halves have
    other keys in App Shortcuts), the window in front is set to that half of the screen it
    is on, without the margins macOS leaves between tiled windows; a window in full screen
    stays as it is. An app that has the item switched off gets its window set the same way
    if the window can be moved and resized; a window of a fixed size stays where it is. An
    app that is slow to answer is left alone once 2 seconds have passed since the press.
    Move & Resize is listed from macOS 15 on only, which brought that menu; on macOS 14 a
    stored one does nothing, and Import… leaves such actions out of a settings file.
  - Enter or Exit Full Screen sends ⌃⌘F, the key of View › Enter Full Screen.
  - Notification Center and Control Center (under System) send 🌐N and 🌐C, the keys of
    macOS for them.
  - Smart Zoom (under Navigation) does what a double-tap with two fingers does on a
    trackpad: the app in front zooms in on what is under the pointer, and out again the
    next time. What it zooms to is the app's choice: Safari and Chrome take the column
    under the pointer, Preview a PDF or a picture (the first press on one you just opened
    can be a step of its own, such as to the page's width), TextEdit its text. An app that
    does not know it does nothing (Finder, Terminal, System Settings). With the pointer on
    an app's icon in the Dock, macOS shows that app's windows. From the Shortcut Ring it
    zooms where the pointer was when you opened the ring, not where your hand ended up.
  - Going back to version 1.1.4 or earlier: those know none of these actions (Media,
    Display, Move & Resize, Enter or Exit Full Screen, Notification Center, Control
    Center). There a key, or a button macOS sees, that has one does what it does by
    itself, and a Logitech button that Scrollio takes from the mouse does nothing; its row
    reads "Default" and the binding stays stored. A direction of Gestures or a place of
    the Shortcut Ring with one runs nothing there (the place shows empty) and is kept.
    Their Import… leaves such actions out of a settings file. The same holds for Smart
    Zoom and Zoom in version 1.2.2 and earlier.
- Precise Pointer (under Pointer in a row's menu): while you hold its button or key, the
  pointer moves at a share of its speed, for fine work such as a pixel in a picture, a
  handle or a narrow divider. How much is "Speed while held" under Mouse › Precise
  Pointer: 10 to 80 %, 30 % unless you change it, the same for every mouse. A drag goes
  on while you hold it (hold the button or key, press the left button and move), at the
  same speed, and apps are told where the pointer is and how far it moved. For drags a
  mouse button or a function key (F1 to F20, which can be set alone) suits it best: the
  ⌘, ⌥, ⌃ or ⇧ of a key combination is held too, and a click or drag gets it (⌃ and a
  click is a right click). The pointer
  stops at the edges of the screens as it always does, and crosses from one screen to
  the next. Let go and it has its full speed again; so it has when Scrollio pauses, the
  Mac sleeps or another user takes over, and when the mouse moves again after it has
  rested for 20 seconds (press again to go on). A gesture hold and a Shortcut Ring that keeps
  the pointer still come first: while one of them holds the pointer, Precise Pointer
  waits, and goes on from there. It is offered to buttons and keys (an app's own under
  Apps too), not to the gesture directions or the places of the Shortcut Ring, where a
  press would end it at once. Version 1.1.4 and earlier do not know it: there a key, or
  a button macOS sees, does what it does by itself, and a Logitech button that Scrollio
  takes from the mouse does nothing; its row reads "Default" and the binding stays
  stored. Their Import… leaves such a button or key out.
- "Open Web Address…" asks for the address in a small popover: a web page
  ("example.com" is "https://example.com"), or an address another app opens, such as
  mailto: or obsidian://. The line under the field says what a press will open, and
  Done waits for an address that can be opened; a file's address (file:) is for "Open
  App or File…". A press opens it with the app macOS has for it, the default browser for
  a web page. The row shows the address short ("example.com/docs") with a globe, an
  envelope for an e-mail address, a link for any other. Scrollio shows no website's
  icon: it would have to fetch it, and Scrollio makes no network request.
- "Run Shortcut" lists your shortcuts of the Shortcuts app in a submenu, by name. The
  list is asked of the Shortcuts app's own tool ("shortcuts list") each time the submenu
  opens, and the one from before is shown at once meanwhile. A press runs the shortcut
  by its name with that tool ("shortcuts run"), started as a script is: as a program of
  its own, not with Scrollio's access. It gets no input (no selected text or file). A
  shortcut that ends with an error within 5 seconds of the press gets a message: that
  it can't be found (renamed or deleted in Shortcuts: choose it again) or that it ended
  with an error.
- A row's menu ticks the action the row shows (a listed one inside its group, which gets
  a dash), and so do the menus of the Shortcut Ring's places and of the gesture
  directions ("Default" or "No Action" is ticked while there is none). Under Gesture
  Navigation and the Shortcut Ring, while one is the row's action, "Show in Gestures" or
  "Show in Shortcut Ring" leads to its pane. "Own Gestures…" under Gesture Navigation
  gives that button gestures of its own (see [Mouse gestures](#mouse-gestures)); it is
  ticked while the button has them.
- The listed shortcuts (Select All, Undo, Copy and the rest) press the right key on every
  keyboard layout, and keys are named as your keyboard names them. Spotlight, the
  screenshots, Next Window, Fill Screen, Center Window, Return to Previous Size, Desktop on
  the Left and Desktop on the Right use the keys you gave them in System Settings › Keyboard ›
  Keyboard Shortcuts. If one is switched off there, its standard keys are pressed, for an app
  that has taken them over (the two desktop actions then send nothing and say so). macOS's own
  key for Next Window depends on its language: ⌘` in English, ⌘´ in German, ⌘< in Italian and
  Slovenian. Where your keyboard has no such key, Next Window presses the key of "Cycle Through
  Windows", which Finder, Terminal and some other apps have in their Window menu, and where
  there is none either, nothing: Scrollio never presses the shortcut of another letter or digit
  instead.
- Back and Forward (under Navigation) press ⌘← and ⌘→. Browsers go back and forward with these
  keys (while you type in a text field they move the cursor there instead). Finder, System
  Settings, Preview, Dictionary, Music, TV, Books and Font Book have other keys in their menu,
  which depend on your keyboard layout: ⌘[ and ⌘] on a US keyboard, ⌘Ö and ⌘Ä on a German one.
  There Scrollio presses those (Music, TV, Books and Font Book can only go back). macOS 14 does
  not say which keys they are on another layout: there Back and Forward stay ⌘← and ⌘→ but with
  a US keyboard. Other apps can use the same keys for something else, so they always get ⌘← and
  ⌘→: for one that goes back with another key, add it under Apps and record that key for the
  button there.
- Drag to Scroll and Auto Scroll (under Scrolling in a row's menu, for a button or a key)
  make the mouse itself scroll the view under the pointer, up and down and sideways:
  - Drag to Scroll: while the button is held the pointer stays where it is and the page
    follows the hand. Let go during a quick move, the page glides on and slows down; let
    go still, it stops at once. During the glide the pointer is free again; a turn of the
    wheel, a click or another button ends the glide. A click or another button also ends
    a drag whose button is still held (the way out when a button's release was lost). A
    hold without a movement is the button's own click, sent at the release, as with the
    scroll keys. A hold whose hand rests for 20 seconds ends by itself (press again to go
    on).
  - Auto Scroll: a press sets an anchor where the pointer is and shows a small mark
    there; the farther the pointer goes from it, the faster the view under the pointer
    scrolls that way (nothing within 10 points of it; up and down and sideways each on
    their own). Any
    click, Esc, its button or key again, a turn of the wheel or another app coming to the
    front ends it, and the click that ends it goes nowhere; other keys go on to the app.
    Held down and moved, it ends when the button or key is let go, as in Firefox. A
    button set to Auto Scroll no longer clicks.
  - Both work in every app, also one whose scrolling is left to macOS, with smoothing off
    and while "Change scrolling only in these apps" leaves the app alone: they are a
    button's actions, not the wheel's, and the Scrolling settings (feel, speed, reverse)
    do not change them. The page moves by pixels, as with a trackpad, without bouncing
    at its ends and without swiping between pages. Neither can be a place of the
    Shortcut Ring. Each use leaves one line in the `scroll` log
    ([troubleshooting.md](troubleshooting.md), "Diagnostics").
  - Going back to version 1.1.4 or earlier: there such a key, or a button macOS sees,
    does what it does by itself, and a Logitech button that Scrollio takes from the mouse
    does nothing (the binding is kept for a later version); Import… there leaves it out
    of a settings file.
- To record a button or a key, click + and press it. Esc, a left click, closing the
  popover or switching to another app ends the recording.
- Click, Double Click and Hold: a mouse button other than the left and the right one
  can have an action for each way it is pressed. The end of a row's menu says which
  press the row is for ("Click", "Double Click" or "Hold", ticked); choose another and
  the row is for that press ("Undo Change Press"). A row for a Double Click or a Hold
  is listed with the other buttons and keys and says so after the button's name ("Back
  button · Double Click"); the button's own row stays its Click. On a button of your
  mouse that reads "Default", Double Click or Hold adds a row for that press and opens
  its menu. A key, and the left and right buttons, have Click alone.
  - A button with only a Click works as before: its action runs at the press.
  - With a Double Click, a second press within the double-click time of macOS runs it.
    A single press then waits that long before its Click runs: its action, or the
    button's own click, sent then where it was pressed.
  - With a Hold, holding the button for 0.35 seconds runs it. Let go sooner and its
    Click runs as you let go (with a Double Click too, after the double-click time).
  - An action that lasts while the button is held (a modifier key, a scroll key, Drag
    to Scroll, Auto Scroll, Precise Pointer, the Shortcut Ring, Gesture Navigation)
    starts at the 0.35 seconds on Hold and lasts until you let go; on Double Click it
    lasts while the second press is held. Such an action on Click beside a Double Click
    starts at the 0.35 seconds too; beside a Hold, a Click with the mouse kept still is
    only ever a short press, so it is pressed and let go at once (a scroll key's short
    press is the button's click, as always).
  - An action on Click that uses the movement of the mouse (Gesture Navigation, Drag to
    Scroll, Auto Scroll, Precise Pointer, the Shortcut Ring, a left, right or middle
    click that can drag) does not wait: it starts as soon as the mouse has moved more
    than about 10 points, so a quick flick is a gesture beside a Double Click or a Hold
    too. For the Hold, keep the mouse nearly still; a press that moves is not the first
    one of a double click. Where the Hold's own action uses the movement as well, only
    the 0.35 seconds tell the two apart, and a flick that is let go before is the
    Click's. The middle button with a Double Click, and without a Click or a Hold, can be
    dragged with at once as well.
  - A Double Click or a Hold without an action ("Default") is as if it were not there:
    its line says "Does what the button's Click does."
    An app's own Buttons have the three presses too; what counts is what the app in
    front has for the button when it goes down. A Logitech button works the same way.
    Each Double Click or Hold, and each Click that waited, leaves one line in the `app`
    log, which names the button and what ran, never the action.
  - Going back to version 1.1.4 or earlier: they know Click alone. A Double Click or a
    Hold (in Buttons or an app's own) is kept as it is stored and does nothing there, and
    no row shows it; the button's own Click works as before, and coming back to this
    version shows the row again. A settings file with them leaves them out when it is
    imported there. (In versions 1.0.0 to 1.0.5 an app that has a Double Click or a Hold
    among its own buttons is kept as stored as a whole, so none of its settings count
    until you come back; their Import… keeps the app and leaves those buttons out.)
- A keyboard shortcut you record ("Keyboard Shortcut…" in a row's menu) can have a name
  and an icon, since "⇧⌘R" does not say what it does. One popover has the keys, the name
  and the icons, and keeps its size: it asks for the keys first (what is under them is
  dimmed meanwhile), and once they are there you can type a name and click an icon, both
  if you like. A press on the keys ("Change") records others and keeps the name and the
  icon; Esc then goes back to the keys that were there. "Done", Return or a click
  elsewhere closes the popover and keeps what you set. Keys that do the same in every app
  become the listed action (⌘C is Copy, ⌘Space Spotlight while macOS has it on). All others stay the
  keys you pressed, also when an app has a listed action on them: ⇧⌘G is "Go to Folder" in
  Finder and Ungroup in Figma, so its name is yours to give. On a row that already has recorded
  keys, the pencil beside them (or "Keyboard Shortcut…" in the menu) opens it with them. The row then shows the icon and the name,
  and the keys after them in grey. The icons:
  - "No Icon" comes first, then about 200 symbols in seven groups, the common ones first,
    then those for design, photo and video (lasso, crop, layers, align, eyedropper, text
    size, keyframe …).
  - The search finds them by their names in the language of the app, and by what they are
    for in English words ("upload", "gradient"). Under "More Icons" it also finds about
    2,000 other symbols of macOS, by the English words of their names and by some everyday
    ones ("coffee", "calculator"). An icon that one of
    Scrollio's own actions shows is found by that action's name too, in the language of the
    app ("Copy", "Kopieren"). One character or emoji typed into the search is offered first;
    the smiling face beside it opens the emoji of macOS.
  - "Your Picture…", the other button beside the search, takes a PNG, JPEG, HEIC, SVG or PDF; you can also drop the file on the
    icons. Scrollio keeps a small copy (at most 96 × 96 pixels), not the file: the icon
    stays when the file is gone, and goes with a settings file you export. A black, white
    or gray picture on a transparent ground (the usual SVG icon) is shown in the color of the
    text, or on a colored place in white or dark, as a symbol is; any other keeps its colors. A file of
    more than 64 MB or 64 million pixels is not taken, nor is a picture that shows nothing. A picture in a settings file is checked before it is opened, and left out if it is not a small PNG.

  A listed shortcut, an app to open and a mouse button have
  their own names and take none. The name and icon belong to that one button (or that
  one place of a ring, or that one direction of a gesture), not to the keys: the same
  keys can be called something else elsewhere. A name is one line of at most 24
  characters.
- Going back to version 1.0.5 keeps the recorded keys, but 1.0.5 knows nothing of names
  and icons, of an app's own gestures, of an app's own ring or of an app's own thumb
  wheel. It drops the names and icons the first time it saves the buttons, the ring or
  the gestures (a change in that pane, or an import), and every app's own gestures, ring
  and thumb wheel the first time it saves the list of apps (a change in the Apps pane,
  or "Smooth Scrolling in …" in the menu bar menu). Export…, Import… and Restore… in
  1.0.5 save every setting first, so they drop all of it at once, from the file Export…
  writes too. Coming back to this version does not bring them back: export your settings
  in this version before you go back, and importing that file here later does.
- Going back to version 1.3.2 or before: those know no pictures of your own and no colors
  of the ring. They show the keys instead of the picture and the ring without colors, and
  drop both the first time they save the ring, the buttons or the gestures (for an app's
  own any change under Apps; or an import). They refuse a settings file larger than 2 MB,
  which only many pictures make.
- Going back to version 1.1.4 or before: those know no web address and no shortcut of
  the Shortcuts app. A button or key that opens one (in Buttons or an app's own) is kept
  as it is stored and does nothing there, and no row shows it; the others work as
  before, and coming back to this version shows it again. A place of the Shortcut Ring
  with one is empty there, and lost once that version saves it (a change in Shortcut
  Ring; for an app's own ring any change under Apps, or "Smooth Scrolling in …" in the
  menu bar menu; or an import). A settings file with them leaves those actions out when
  it is imported there.
- Going back to version 1.2.0 or before: those know an app on the list only by its place.
  They read the list as it is and drop the identifiers the first time they save it (a
  change under Apps, "Smooth Scrolling in …" in the menu bar menu, or Export…, Import…
  and Restore…). Back in this version, each app's identifier is learned again while the
  app is at its stored place.
- Going back to version 1.2.2 or before: those know no gestures of a button's own. Such a
  button runs the shared gestures there, and its own are lost once that version saves the
  buttons (a change in Buttons; for a button of an app any change under Apps, or "Smooth
  Scrolling in …" in the menu bar menu; or Export…, Import… and Restore…). The key "Zoom"
  of an app with its own settings is lost the same way, with the list of apps; the one of
  Scrolling is only without effect there.
- A drawing of the mouse lights the button each row is about. The MX Master 4, the MX
  Master 3 and 3S, the MX Master 2S, the MX Anywhere 3 and 3S and the MX Vertical each
  have a drawing of their own, from above and from their thumb side, where the side
  buttons are (on an MX Master also the thumb wheel and the thumb panel, or the gesture
  button in the thumb rest): the drawing turns to the side the row's button is on. Any
  other mouse is drawn as a plain one. With one of these mice, its buttons are listed in
  the order they sit on the mouse, and any other buttons and keys under them:
  - MX Master 4: Middle button, Mode shift button, Thumb wheel, Gesture button, Forward
    button, Back button, Thumb panel.
  - MX Master 3 and 3S, and MX Master 2S: Middle button, Mode shift button, Thumb wheel,
    Forward button, Back button, Gesture button.
  - MX Anywhere 3 and 3S: Middle button, Mode shift button, Forward button, Back button.
  - MX Vertical: Middle button, Pointer speed button (the one on its top), Forward
    button, Back button.

  The MX Master 2S, the MX Anywhere and the MX Vertical were drawn and set up from
  Logitech's descriptions of them; they have not been tried on the mice themselves yet.
- Another mouse app can take a button before Scrollio sees it. When you press such a
  button after "+", Scrollio says "LinearMouse takes this button before Scrollio can", with
  that app's name, or "Another app takes this button before Scrollio can" when it cannot
  tell which app it was. Turn the button off there, or quit that app; until then an action
  set for the button in Scrollio does not run either.
- On a Logitech mouse, buttons that macOS does not report (such as the gesture button,
  the mode shift button and the thumb panel) can have actions too. With a Logitech mouse
  connected, a button, a key or a gesture can also run a Logitech action: switch the
  wheel mode, change the pointer speed, or switch the mouse to another computer. With
  more than one Logitech mouse it runs on the one whose button you pressed; from a key or
  from a mouse of another make, on the one on which you last pressed a button with an
  action.
- A row says when its button is also a scroll key, or when another app (Logi Options+)
  may take it over.
- Removing a button or an app can be undone (Edit › Undo), and so can every change of a
  button's row, in Buttons and in an app's Buttons part: its action ("Undo Change
  Action"), the name or icon of its keys ("Undo Rename"), its own gestures ("Undo Change
  Own Gestures") and, in Buttons, "Which Button Is This?" ("Undo Which Button"); Undo, of
  a removal too, selects the row it changes and shows
  it: Buttons comes forward from another pane, or Apps with the app's page on its
  Buttons part (also after that page closed); an app removed from Apps comes back
  selected in the list, which comes forward too. On a button of your mouse,
  "−" and Delete set it back to "Default" ("Clear Action"), as "Default" in its menu
  does; on a row that reads "Default" already "−" is off.
- A button without an action reads "Default": it does what it does by itself. Where that
  is certain, the effect stands in parentheses, in the row and in its menu: "Default
  (Back)", "Default (Forward)", "Default (Middle Click)", "Default (Switch Wheel Mode)"
  for the mode shift button, and "Default (Scroll Sideways)" for the thumb wheel; the
  row's tooltip says it in a sentence. Finder ignores the click of the Back and Forward
  buttons, so there Scrollio presses the keys of its Go menu for them, as the actions Back
  and Forward do. Only while Finder is in front and under the pointer, without a modifier
  key, and not for a row of Finder's own that reads "Default" (Apps), a button that is a
  key of "While you hold a key", or a mouse left to macOS. Where a press does not reach the app, the row reads
  "No Action" and says why: "A press runs Mission Control." (another row's button with
  fewer modifier keys runs) or "Scrollio keeps it for another row, so a press does
  nothing." (Scrollio catches that control for another row or a hold key). A key without
  an action reads "Default", "Does what the key does on its own." On an MX Master, the
  free Gesture button and Thumb panel say what they are good for while no button does it
  yet: "Good for Gestures or the Shortcut Ring." (or only the one still without a
  button); a line only, nothing is assigned.
- Buttons for one app: an app's page in Apps (add the app there, or open it in the list)
  has four parts, chosen at its top: Scrolling, Buttons, Gestures and Shortcut Ring; the page
  opens on the part you looked at last, for any app. Scrolling asks "Scrolling in Figma":
  Same as Scrolling, Own Settings (the Scrolling settings for that app alone, under the
  pop-up) or Left to macOS (not smoothed, not reversed, as an app off the list scrolls
  while "Change scrolling only in these apps" is on; only the Thumb wheel box, which
  still acts, shows under it; see [scrolling.md](scrolling.md)). In Buttons the app
  holds only the buttons that do something else in it, and every other button does
  what the Buttons pane says (as Logi Options+ does it). + offers the buttons of your
  mouse, "Record a Button or Key…" and the buttons the Buttons pane gives an action; a
  new row starts with the action it has in other apps, and the line under each row says what that is
  ("In other apps: Mission Control", "In other apps: Default (Back)"). "Default" lets the
  button do what it does by itself in that app. A row's menu starts with "Same as Other
  Apps (Mission Control)", the action the button has in other apps in the brackets (its
  effect, or "Default", for a button without one): it gives the button back to the
  Buttons pane, as − does. These rows count while the app is in front (the app in
  front, not the one under the pointer: the actions go to it); while Scrollio's own Settings are in
  front, every button does what Buttons says. Nothing stays general: + offers the button
  that opens the Shortcut Ring or runs Gesture Navigation in the Buttons pane too (such
  as the MX Master 4's thumb panel), and a row's menu is the Buttons pane's, the Shortcut
  Ring and Gesture Navigation among it ("Show in Safari › Gestures" and "Show in Safari ›
  Shortcut Ring" open the app's parts). A button that opens the ring while the app is in
  front opens the app's own ring
  if it has one, else the general one; one that runs Gesture Navigation runs its own
  gestures if it has them, else the app's own, else the general ones. A gesture button
  that + adds starts with the gestures of its own it has in Buttons, and "Own Gestures…"
  in its row's menu changes them for this app alone. A Logitech
  button that no binding of the Buttons pane uses is taken from the mouse only while an
  app that gives it an action is in front, and is the mouse's own again in every other
  app. In the list of apps, each app's line says in words what it has of its own
  ("Own: scrolling and 2 buttons", "Own: ring", "Nothing of its own yet"; cut off in
  a narrow window, whole in the tooltip with where the app is), and small marks say it
  too (scrolling settings, buttons, gestures, a ring); a click on one opens the page on
  that part. The page's box says the same under the app's name, with "Show in Finder",
  and a small dot marks each part the app has settings of its own in.
  The Scrolling, Buttons, Gestures and Shortcut Ring panes each end with a line that
  names the apps the list marks for that kind ("Different in Safari and Figma"; of four
  or more the first two and "3 more"): a name opens that app's page on that part,
  "3 more" the list. With no such app there is no line.
  While "Change scrolling only in these apps" is on, every app on the list has its
  scrolling changed, also one you added only for its buttons, gestures or ring, and its
  page says so under the app's box: to leave its scrolling to macOS, choose Left to
  macOS in "Scrolling in Figma" on its Scrolling part. The line goes by how the app
  really scrolls: with Same as Scrolling, by the Scrolling settings. While the page is
  open a choice there only fades the line out or in, so nothing under it moves.
- An app on the list is known by where it is on the disk, or else by its identifier
  together with its file name. So an app keeps its settings when
  you move it, or when it puts every update into a new folder, as Autodesk Fusion does
  (`~/Library/Application Support/Autodesk/webdeploy/production/…`), and "+" and the menu
  bar menu show it as the one on the list. The place comes first: two copies of an app
  that are both on the list each keep their own settings. A copy that is not on the list
  gets the settings of the one that is when both have the same identifier and the same
  file name (two Unity editors, both `Unity.app`; not Xcode and Xcode-beta); to give it
  its own, add that copy with "+" › "Choose in Finder…". For an app you added in version
  1.2.0 or before, Scrollio learns the identifier from the app at its old place: at the
  start, when that is in an Applications folder or in your Library's Application Support,
  else when the app runs from there. If nothing is left there, add the app once more and
  remove the old entry. What Finder shows of Autodesk Fusion (`~/Applications/Autodesk Fusion.app`) only
  starts the real app; chosen there, it stands for the real one.
- The buttons at the bottom of an app's parts are named by what they do, while the panes
  keep "Reset to Defaults": "Remove All Buttons" under an app's Buttons part removes all
  of the app's own buttons and its own thumb wheel action at once (every button does
  what the Buttons pane says again); "Copy from Scrolling", "Copy from Gestures" and
  "Copy from Shortcut Ring" make the app's own settings a copy of the pane's as they are
  then; "Use Suggested Shortcuts" (for an app with suggested shortcuts, instead of "Copy
  from Shortcut Ring") puts them in. Each can be clicked only while the app differs from
  where it leads; for a few seconds after a click it reads "Undo", and Edit › Undo
  ("Undo Copy from Gestures in Figma") brings everything back, also after the page
  closed. The switches stay as they are, but for "Use Suggested Shortcuts" while the app
  uses the general ring: it turns "Use settings from Shortcut Ring" off, and Undo turns it
  on again. An app that keeps a ring of its own for later has it off then: the switch
  brings that ring back.

## Mouse gestures

- Hold the button that has the action Gesture Navigation and move the mouse: up, down,
  left and right each run an action, and letting go without moving runs one more.
- The button to hold is chosen in the Gestures pane's first row, "Button to hold": its
  pull-down lists the buttons of the connected mouse in the order they sit on it, each
  with what it does now in grey ("Back button — Back, will be replaced"; a button
  without an action as its row says it, "Default (Back)"), then "Record a Button…" (press
  the button while the recorder waits at the pull-down; it says what the caught button
  loses, "Replaces: Copy") and "Show in Buttons". A choice gives that button Gesture Navigation in Buttons, where it is
  stored, as choosing it on the button's row there does; the button that had it until
  then goes back to "Default", so one button runs the gestures. The row, the preview and
  the folded settings show it at once, and Edit › Undo ("Undo Change Button to Hold")
  puts back what was there. While two or more buttons run the gestures, the pull-down
  reads "Multiple" and offers no button to choose, only gestures of its own for each of
  them ("Own Gestures for Back button…") and "Show in Buttons".
- Each of the five takes one of the listed actions, or a key combination you record
  there ("Keyboard Shortcut…"), with a name and an icon if you like, as a button's (see
  [Buttons and keys](#buttons-and-keys)). It is sent as a place of the Shortcut Ring
  sends it; the recorder takes what a place takes (a key combination, or the Back or
  Forward button, which is the Back or Forward click). The preview shows its icon, or
  else its keys. Version 1.0.5 and older shows such a direction as "No Action" and runs
  nothing for it (what going back to 1.0.5 drops: [Buttons and keys](#buttons-and-keys)).
  A change, here or on an app's page, can be undone ("Undo Change Action", "Undo Rename"
  for its name or icon): Undo shows the pane or the app's page with the row selected
  (not for Left and Right while the desktops follow the hand, whose rows then take no
  choice: the value comes back all the same).
- Two modes: "One action per hold", and "Follow the hand", in which moving sideways
  slides the desktops with your hand, like a trackpad swipe. "Follow the hand" uses a
  private macOS interface; where it is missing, the mode is not available.
- Volume Up and Volume Down follow your hand, in both modes (in "Follow the hand" as Up
  or Down: Left and Right are the desktops there). The first step comes where every
  action runs, and for 0.25 s nothing follows it, so a flick is one step of the volume,
  as the key makes it, also when your hand comes back before you let go. Keep the button
  down and move on, and the volume goes on in quarters of a step, one for every 24 points
  of travel; move back and it goes back; let go and it stays. A quick hand gets whole
  steps too, at most 20 presses a second. The steps are the volume keys of an Apple
  keyboard (for a quarter with ⌥⇧, which is how macOS itself makes small steps), so macOS
  shows its volume display. Only movement along the direction's own axis counts, and none
  while another button you press meanwhile uses it (another gesture, the Shortcut Ring,
  Drag to Scroll). A hold ends by itself after ten seconds, as every gesture's.
- "Up and Down follow the hand too", a switch for "Follow the hand", off until you turn
  it on: an Up or Down direction whose action is Mission Control, Show Desktop or Apps
  opens that view with your hand, like the trackpad gesture, instead of running once.
  The view starts to move where the action would have run (after about 40 points
  of travel, so a click and the jolt of a press show nothing), goes back as your hand
  goes back and never past where it started, and when you let go macOS finishes it or
  puts it back, from how far it is and how fast your hand was moving. "Swipe speed" sets
  how far the hand goes for the whole view (at 1, two fifths of the screen's height,
  between 320 and 600 points; three quarters of that for Apps). A quick flick still
  opens the view in one go, as it did before: let go while the view has moved less
  than a fifth of the way, with the hand still moving that way at one whole view a
  second or more, or let go in the very moment the view would start to move, the view
  goes back and the action runs once. A slow small move that is let go goes back and
  runs nothing.
  Mission Control follows on every macOS that has "Follow the hand", Show Desktop and
  Apps on macOS 27 and later (before that they run once; before macOS 26 Apps is called
  Launchpad).
  Everything else is as before: every other action runs once (volume follows your hand
  anyway, see above), Left and Right are the desktops, the click is the click. The preview shows a direction that follows as its
  view opening with the hand, and one that runs once as its view in one go. It draws
  the views as the Mac has them: Mission Control without the menu bar, its Spaces bar
  along the top edge with the names of the desktops (their pictures only come when the
  pointer goes up there), the windows side by side and the wallpaper as it is; Apps as
  a panel over the windows on macOS 26 and later, Launchpad's grid before. An app's own
  gestures have the switch too, and the app in front when you press decides.
- A direction that could follow the hand runs its action once instead: where the view's
  trackpad gesture is switched off in System Settings › Trackpad › More Gestures (the
  Dock would ignore the motion; Scrollio reads those switches and never changes them;
  Apps has no switch of its own there from macOS 26 on: Show Desktop's counts for both,
  and the row of Apps says so);
  while macOS does not let Scrollio post events; while the thumb wheel's "Follow the
  wheel" still slides the desktops or rests after a turn (a gesture never takes that
  swipe over for another motion; the slide finishes by itself, as before); and while
  that view is showing: the same move again closes it at once.
- While a view that one of Up and Down opens with your hand is showing (Mission
  Control, Show Desktop or Apps), the other of the two puts it away with your hand, as
  the trackpad's opposite gesture does, instead of running its own action and putting
  its own view on top; a quick flick that way closes it in one go. Within one hold a
  view only goes back to where it started: the hand going on the other way opens
  nothing.
  What is showing, Scrollio takes from what it hears and from what it did. With the
  switch on it listens for macOS's own word that Mission Control or the desktop is
  shown and that the view was left, however it was opened (the Dock and the window
  manager name such notifications; where they come, they decide). Nothing is said
  about Apps, and the word may not come at all. Then Scrollio goes by what it did
  itself: a view that one of its gestures opened with your hand (moved at least a fifth
  of the way and let go to open) or that one of its actions opened in one go (a flick,
  a button, the Shortcut Ring) counts as showing for a minute, and no longer once you
  click (a click on a window, on the desktop or beside the panel is how Mission
  Control and Apps are left; Show Desktop stays, a click on a file is its use), another
  app comes to the front (Finder may while Show Desktop is showing), the desktop in use
  changes, the Mac sleeps or Scrollio is paused. A view you closed with Esc may
  therefore still count as open: the next opposite move then does nothing (Mission
  Control) or shows the desktop (Apps) once, and counts the view as closed again; the
  same move opens it, as it always did. Where the trackpad gesture for App Exposé is
  on in System Settings, a Mission Control that Scrollio only knows from itself is not
  put away with your hand (that move could show the app's windows instead): the
  direction keeps its own action. The switch's tooltip says this in short, in "Follow
  the hand" where something can open with your hand.
- A view that is opening with your hand goes back at once when the button is held for
  more than ten seconds, when the Shortcut Ring opens, when the desktop in use changes
  (not for the change Scrollio's own swipe of the desktops has just made, a gesture's
  or the thumb wheel's: macOS tells of it up to half a second late), when the screens
  change (one is added, taken away or moved, or gets another size; not when only the
  Dock changes its size or place) or the displays go to sleep (the desktops' swipe too,
  for these two, with a line in the log), and when Scrollio stops (sleep, another user,
  Pause, quit). What a gesture had not sent yet when it was let go is not sent after
  one of these. About its own views the Dock is asked one thing at a time: before
  Scrollio asks it for Mission Control, Show Desktop or Apps in one go, from any
  button, gesture or place of the ring, a view that is still opening with your hand is
  taken back first. A swipe of the desktops that still runs is left to finish, the thumb
  wheel's too, as before; and the keys that move a desktop, or a key combination you
  recorded, are sent as they are. No gesture sends both a swipe and the action of the
  same direction, but for the flick, whose swipe is taken back before its action runs.
- "Freeze pointer during a gesture" keeps the pointer where it is while you hold the
  button. While the mouse tracks every button that runs the gestures itself ("Let the
  mouse track the gesture"), the mouse holds the pointer still whatever the switch says:
  it then reads on, dimmed, with the reason, and shows your own choice again afterwards
  (the stored value never changes). With some buttons tracked and others not, the switch
  decides for the others and says so.
- An app can have gestures of its own. Its page in Apps (add the app there, or open it
  in the list) has a "Gestures" part. "Use settings from Gestures" is on for every app;
  turn it off and the app gets everything of the Gestures pane but the button to hold,
  in the pane's order: the mode with "Up and Down follow the hand too", the five
  directions, "Invert left and right", "Freeze pointer", the swipe speed and, while a
  connected mouse can do them, the two switches of a Logitech mouse. They start as a
  copy of the pane's at that moment and are set the
  same way ("Keyboard Shortcut…" with a name and an icon too). They run while the app is
  in front when you press the button (the app in front, not the one under the pointer:
  the actions go to it); the gesture keeps them until you let go, whatever comes to the
  front meanwhile. While Scrollio's own Settings are in front, the pane's gestures run.
  Whether the mouse tracks a button's hold itself follows the app in front too (a button
  that is down keeps what it had until it is up). In "Follow the hand" (the app's own
  mode) Left and Right on the app's page say so, as in the pane. The button to hold is
  the Buttons pane's, unless the app's Buttons part gives it another action or gives
  another button Gesture Navigation. The app's Gestures part begins with "Button to
  hold", which says which button runs the gestures there ("Gesture button, as in other
  apps", "Back button, only in Figma", "Back button as in other apps; Thumb panel only in
  Figma", "None in Figma") and has a button that goes
  there: "Show in Buttons" (the Buttons pane, that row selected), "Show in Figma ›
  Buttons" (the app's Buttons part, that row selected) or "Set Up…", which records a mouse button
  right there and gives it Gesture Navigation in that app only. While only an app's own button runs
  Gesture Navigation, the Gestures pane says in which apps and with which button, and
  its "Show in Figma › Buttons" (with the app's name) shows that app's Buttons part. "Copy from Gestures" under the app's
  gestures puts them back to a copy of the pane's as they are then (all of them, the
  actions with their names and icons too); the switch stays off, and Edit › Undo takes
  it back. While no button runs Gesture Navigation with the app in front, "Directions",
  "Behavior" and "Logitech mouse" fold the app's gestures away, as in the pane: a click
  on one opens it. Turn the switch on again and the app's gestures are kept for later.
  An app added for its gestures has its scrolling changed too while "Change scrolling
  only in these apps" is on, as one added for its buttons (see [Buttons and
  keys](#buttons-and-keys)).
- A button can have gestures of its own: with two buttons for gestures, one can move
  windows and the other switch desktops. "Own Gestures…" in the menu of the button's row
  in Buttons, under Gesture Navigation, opens a sheet; "Own Gestures for Back button…" in
  the menu of "Button to hold" opens the same one. Turn "Use settings from Gestures" off
  there, and the button has a mode, "Up and Down follow the hand too" and the five
  directions of its own, which start as a copy of the pane's. "Done" keeps them, with one
  step of Edit › Undo ("Undo Change Own Gestures"); "Cancel" and Esc change nothing.
  - Everything else is shared by every button: "Invert left and right", "Freeze pointer",
    the swipe speed and the two switches of a Logitech mouse. "Reset to Defaults" of the
    Gestures pane leaves the gestures of a button's own alone.
  - A button's own gestures count in every app, also in one that has gestures of its own;
    there the shared rest is the app's. For other gestures in one app, give the button a
    row in that app's Buttons part: its "Own Gestures…" is for that app alone, and with
    "Use settings from Figma › Gestures" on, the button runs the app's.
  - They belong to the button and its action: with another action, or without its row,
    they are gone (Undo brings them back), and when you choose another "Button to hold"
    they go to that one. A Click, a Double Click and a Hold of one button can each have
    their own.
  - The row in Buttons and "Button to hold" say which buttons have their own. While every
    button that runs the gestures has, "Directions" in the Gestures pane is folded: no
    button uses it.
  - With two such buttons held at once, a movement runs the gesture of the one you
    pressed first.
- With a Logitech MX Master, the mouse can track the gesture itself (Beta), and an MX
  Master 4 can pulse when a gesture locks in.
- "Switching speed", under Desktops in the Gestures pane, says how fast Desktop on the Left
  and Desktop on the Right bring the next desktop, whoever runs them: a button, a key, a
  direction in "One action per hold", the Shortcut Ring, or the thumb wheel's Switch
  Desktops in steps. It is one setting for all of them, and in every app.
  - "Left to macOS" (the default) presses your shortcut for it, and macOS slides the
    desktops in its own time: a good half second (0.55 s) on a display of 60 Hz, nearly a
    second (0.95 s) in a test at 120 Hz, and until it is over a click reaches no window.
    macOS has no setting for that.
  - "Fast" takes 0.3 s and "Faster" 0.15 s for the slide, "Instant" shows the next desktop
    at once. It takes clicks right after. Scrollio then sends the swipe a trackpad would,
    the whole way by itself, so the shortcut is not needed and may be switched off in
    System Settings. The times are the same whatever the display's refresh rate. With
    "Reduce motion" on, the desktops fade in that time instead of sliding, as macOS does it.
  - A press during a slide does not wait: the slide is put at its end and the next one
    begins. At the first and the last desktop nothing happens, as with the shortcut. A
    slide that began is always finished, also when Scrollio quits or pauses or the display
    goes to sleep in the middle of it.
  - The desktops of the display under the pointer switch. Full-screen apps count as desktops.
  - Not changed by it: the keys you press yourself, a trackpad, "Follow the hand" and the
    thumb wheel's "Follow the wheel" (there the desktop goes with your hand, and macOS
    finishes it), a key combination you recorded, and macOS switching by itself when you
    click an app in the Dock.
  - While a swipe of "Follow the hand" or "Follow the wheel" runs, and until macOS has
    finished it (a second at most), the action presses the shortcut, as with "Left to
    macOS": macOS then does one after the other. With the shortcut switched off, a note says
    so while the swipe runs, and once it is let go the action slides. A hand or the wheel that begins a swipe during a slide
    goes on from the next desktop.
  - It uses the same private macOS interface as those two; where that is missing,
    "Desktops" is not in the pane.
- "Reset to Defaults" at the bottom of the Gestures pane puts every gesture setting back
  to what a new installation has: the mode, the action of each direction and of the
  click, the pane's switches and swipe speed, and the desktops' switching speed. The button to hold stays as it is. The
  reset can be taken back: for a few seconds the button reads "Undo Reset" (Edit › Undo
  does the same).
- While no button runs Gesture Navigation, the Gestures pane folds the settings under
  the button's box under their titles (all but Desktops, which is for every button): a
  click on a title opens them, and everything can be set. Once a button runs it, they show as usual.

## Shortcut Ring

A ring of eight shortcuts that opens around the pointer, for any mouse. Give a mouse
button, a Logitech button such as the MX Master 4's thumb panel, or a key combination
the action "Shortcut Ring" (in Buttons, or in the Shortcut Ring pane's "Button or key",
whose pull-down works as the Gestures pane's "Button to hold": the mouse's buttons with
what each does now, "Record a Button or Key…", "Show in Buttons", and Undo, "Undo Change
What Opens the Ring"); nothing opens the ring until you do. A button or key of an app's
own can open it too, only while that app is in front: while nothing else does, the pane
says in which apps and with what, and its "Show in Figma › Buttons" (with the app's
name) shows that app's Buttons part. The pane also sets what the eight places hold.

- Two ways to choose, both always there:
  - Hold: press and hold the button, move the mouse towards a shortcut (it lights by
    the direction of your hand, you need not land on it), and let go. The shortcut
    runs. Back in the middle and let go: the ring closes and nothing runs.
    While you hold the button a click is the ring's, never the app's under it: the lit
    shortcut runs when the click comes up (nothing lit, or another mouse button: the
    ring closes and nothing runs); a click right as you press the button does nothing
    to the ring (in the very first moment, before the ring is on the screen, the app
    under the pointer still gets that click).
  - Click: press the button and let go without moving. The ring stays open: point at a
    shortcut and click it. A click anywhere else (an empty place too), Esc, the button
    again, or ten seconds without moving the pointer close the ring; nothing runs.
- Letting go with a shortcut lit runs it; letting go with nothing lit leaves the ring
  open, however long you pressed, up to ten seconds: a ring held longer than that
  closes by itself and runs nothing (a button's release can get lost, as for a gesture
  hold), so read a new ring's names with the ring left open rather than held. Right
  after the press a shortcut lights only after a longer movement, so that the press
  itself does not choose.
- The ring never takes the keyboard: the app you are in stays in front, so Copy, Paste
  and the other shortcuts go to it. The ring is gone before its shortcut runs (a
  screenshot does not show it).
- It opens on the display the pointer is on, over full-screen apps and on every Space.
  Near the edge of a screen the whole ring stays visible, a little away from the
  pointer, and while you hold the button it is still the direction of your hand that
  chooses.
- "Freeze pointer while the ring is held open" (off for a new ring) keeps the pointer where
  it was while you hold the button, as the same switch of Gestures does for a gesture:
  the direction of your hand chooses, and the pointer is where you left it when the
  shortcut runs. A ring that stays open always has a free pointer, for the click.
- The ring's card in the Shortcut Ring pane is where the ring is edited: it shows the ring
  as it opens, with the name of each shortcut beside its drop. Click a drop (or its name)
  and the ring moves to the left; beside it are the fields of that place: Action, and then
  what the action needs (the keys, their name and the icons of a key combination; the app
  or file; the address; the shortcut), and Color. Another drop switches to that place;
  "Done", Esc or the same drop closes. Every change is kept at once, and Edit › Undo takes
  it back. A typed web address is kept with Return or "Done", or when you leave its field
  with a whole one ("example.com"); half of one, and Esc, leave the place as it was. The
  card has one size: nothing around it moves.
  - Drag a drop onto another to swap the two. A secondary click on a drop (right button,
    two fingers, Control-click) offers "Swap With", which exchanges the place with another,
    with its name, icon and color, and "Clear". "Swap With" is also the last item of the
    place's own menu. Edit › Undo takes a swap back ("Undo Swap").
  - With the keyboard (System Settings › Keyboard › Keyboard navigation) Tab reaches the
    ring, the arrows go round it, Return or Space opens a place. VoiceOver reads each drop
    with its place and what it holds.
- Colors: the ring has none until you give it some. "Color" under the ring paints all of
  it: no color, one of eight, another for each place, or any color of macOS ("Other
  Color…"); the same colors beside an open place paint that one alone. A place with a
  color is filled with it, its symbol white, or dark where white could not be read. The color stays
  with the place when you give it another action, and goes along in a swap. Painting the
  whole ring over single colors can be undone ("Undo Change Color").
- A place holds what a button can: one of the listed keyboard shortcuts (Mission Control
  and Spaces, apps and windows, Move & Resize, editing, Finder, system, media, display,
  screenshots, navigation), the Back or Forward click, a key combination you record
  ("Keyboard Shortcut…"), an app, a file or a script to open ("Open App or File…"), a web
  address to open ("Open Web Address…") or a shortcut of the Shortcuts app to run ("Run
  Shortcut"); or nothing. The Back or Forward click goes to what was under the pointer
  when you opened the ring, not where your hand ended up, and the pointer is there again
  afterwards. An address and a shortcut show their symbol in the ring, as a
  row does. An app shows its
  icon in the ring, a key combination its keys, and the drop in the middle of the ring
  names what is lit. A key combination with a name and an icon (see
  [Buttons and keys](#buttons-and-keys)) shows the icon in its drop, and in the middle
  the name with the keys under it, smaller; with only a name its drop keeps the keys,
  with only an icon the middle shows the keys. In an app's own ring the same keys can
  have another name. An empty place is a small faint drop. A new ring has Mission Control on top and Apps at the bottom, the
  desktops on the left and right, Copy and Paste beside Apps, and a screenshot of a
  selection and Show Desktop beside Mission Control.
- An app can have a ring of its own. Its page in Apps (add the app there, or open it in
  the list) has a "Shortcut Ring" part. "Use settings from Shortcut Ring" is on for
  every app (Edit › Undo takes a turn of it back); turn it off and the app gets eight places of its own and its own "Freeze
  pointer while the ring is held open", which start as a copy of the ring as it is at that
  moment and are set like the pane's. That ring opens while the app is in front (the app
  in front, not the one under the pointer: the shortcuts go to it); while Scrollio's own
  Settings are in front, the general ring opens. The ring that opened stays until it
  closes, with its freeze switch. An app's own ring shows the app's icon, faint, in its
  middle drop while no place is lit, so you see whose ring it is (a lit place shows its
  name there as usual); the general ring never does, nor an app that uses it. The app's
  Shortcut Ring part has the same card as the pane: while the switch is on it shows the
  general ring, colors included, to look at, with "Show in Shortcut Ring"; while it is off,
  the app's own ring with the app's icon, and you edit it there. The page is as high either
  way. What opens the ring is set in the Buttons pane, or for one app in its
  Buttons part: a button or key can open the ring only in that app, or do something else
  there. The app's Shortcut Ring part begins with "Button or key", which says what opens
  the ring there ("Thumb panel, as in other apps", "Back button, only in Figma", "None in
  Figma"; a long app name is cut short so the line keeps to two lines) with "Show in
  Buttons", "Show in Figma › Buttons" or "Set Up…" beside it, as the Gestures part's "Button to
  hold" (a key works here too). "Copy from Shortcut
  Ring" (or "Use Suggested Shortcuts") under the app's ring puts it back where it started (its suggested shortcuts, see
  below, which leave the app's freeze switch as it is; else a copy of the general ring as it is then, with the general ring's freeze
  switch as it is then); the switch stays off, and Edit › Undo takes it back. Turn the
  switch on again and the app's ring is kept for later. An app added for its ring has
  its scrolling changed too while "Change scrolling only in these apps" is on, as one
  added for its buttons (see [Buttons and keys](#buttons-and-keys)).
- Scrollio suggests shortcuts for 100 popular apps (Figma, Photoshop, Final Cut Pro,
  Safari, Word, Xcode, Discord, Zed, GitHub Desktop …: each app's most used ones, Undo
  and Redo on the left and right, zoom on top and bottom, Copy and Paste below). Nothing
  changes by itself: only when you turn "Use settings from Shortcut Ring" off for such an
  app that has no ring of its own yet, or press "Use Suggested Shortcuts" under the ring of
  its page, does its ring start with them instead of the copy ("+" in Apps marks such running apps "Suggested ring" in
  grey), and while its own ring is in use, "Use Suggested Shortcuts" puts them in all eight
  places again, without colors (Edit › Undo takes that back); while your keyboard layout
  leaves places of them empty, a quiet line under the ring says how many. They are ordinary
  places afterwards: change any of them. No suggested place deletes what cannot be
  brought back, pushes or sends anything, or turns your microphone or camera on (a git
  app fetches rather than pushes, a terminal splits its pane rather than clearing what
  it showed). A few do act outside your Mac at one flick: Raise Hand in Teams and Zoom
  (everyone in the call sees it), Archive in Mail and Outlook (the message moves on the
  server) and Save in Postman. A place whose key the app does not document stays empty. The keys are those of your keyboard
  layout (on a German or Slovenian keyboard ⌘Z is still Undo and zoom is the + and
  − keys), and they follow it: after a switch to another layout a suggested place sends
  the same shortcut with that layout's keys, and the ring and its card show those (a
  key combination you recorded yourself keeps its keys; a suggested place you only gave
  another name still follows). macOS moves the shortcuts of an app's menu to keys your
  layout has (Finder's Back is ⌘Ö on a German keyboard, zooming in ⇧⌘ and the key right of Ü
  on a Swiss one). For Finder and Slack (Back and Forward), Music (Back), Notes, Pages, Keynote, Numbers
  and TextEdit (zoom), and Preview, Photos, Freeform, Terminal and Messages (zoom, text size)
  the place takes the key macOS shows in the app's menu. In other apps a shortcut whose key your
  layout types only with Option ("[" on those layouts) takes Scrollio's own Back or Forward
  in a browser, or other keys the app has for it, and else its place is empty (the page says
  how many): filled on such a layout it stays empty, filled on another one it is empty, and
  sends nothing, only while such a layout is in use. So is a shortcut that would be ⌘ or ⇧⌘
  with the key beside the left Shift, which switches windows there (⌘<), as Excel's font
  size. Mail's arrow and
  Delete keys are not suggested (they would type into a text field); where other apps
  zoom out, Outlook's place stays empty rather than Delete, and Excel gets its font
  size.
- "Reset to Defaults" at the bottom of the Shortcut Ring pane puts that new ring back:
  its eight places, without colors, and "Freeze pointer while the ring is held open" off. The button or key
  that opens the ring stays as it is. The reset can be taken back: for a few seconds
  the button reads "Undo Reset" (Edit › Undo does the same).
- How it looks: nine round drops and nothing behind them, one for each place and one in
  the middle. When the ring opens, the places' drops leave the middle one after the
  other, clockwise from the top, and are in their places after a third of a second; you
  need not wait for them, the ring chooses from the first moment. The drop of the
  shortcut you point at grows and moves a little outwards; without a color it also gets
  lighter (darker in light mode), and a place with a color keeps it. The ring goes away at once.
  - On macOS 26 and later the drops are Liquid Glass: they flow out of one drop as the
    ring opens.
  - On macOS 14 and 15 they are the blurred material the system uses for its own
    panels. The movement is the same.
  - With "Reduce transparency" or "Increase contrast" (System Settings › Accessibility ›
    Display) the drops are drawn solid, with a firm outline for Increase contrast.
  - With "Reduce motion" the ring simply appears with every drop in its place, and a
    drop lights without growing gradually.
- With Logi Options+: if Logi Options+ manages your mouse, give the button there a
  keystroke (for example ⌃⌥Space), and record the same keystroke in Scrollio as the
  ring's button ("Record a Button or Key…" in the Shortcut Ring pane, then press that
  button). The
  ring then opens when you press the button and stays open for a click; if Options+
  holds the key while you hold the button, moving and letting go works as well. Use a
  key combination that no app needs.
- On a mouse with a haptic motor whose button Scrollio reads itself (an MX Master 4's
  thumb panel bound in Scrollio), the mouse pulses lightly when a shortcut lights and
  more firmly when one runs. "Pulse when a gesture locks in" in the Gestures pane (the
  pane's, not an app's own) is the switch for these pulses too, and "Haptic feedback"
  under Mouse turns all of them off. A button that reaches Scrollio as a keystroke gets
  no pulse.
- The ring is a pointer tool: it cannot be reached with the keyboard or with VoiceOver's
  keys (VoiceOver is told the name of the shortcut that lights). Everything a place can
  hold can also be given to a button or a key directly.
- Not in a place: the left, right and middle click (they would click where your hand
  ended up), the modifier keys, the scroll keys and Precise Pointer (they only mean
  something while held), Drag to Scroll and Auto Scroll, Gesture Navigation, the
  Logitech actions and the ring itself.
- Not in this version: rings inside rings; an icon of your own for anything but a key
  combination you record; more or fewer than eight places; a step of the Welcome Guide.

## Thumb wheel

The sideways wheel (an MX Master's thumb wheel, or a wheel that tilts) has its own
settings, under Scrolling › Thumb wheel and, with an MX Master, in the Thumb wheel row of
the Buttons pane. They apply to every app, unless an app has settings of its own for the
wheel.

- Action: Scroll Sideways (the default), Zoom, Switch Tabs, Switch Desktops, Back and
  Forward, or Volume. What a step sends: Zoom ⌘+ and ⌘− (the keys that apps' menus have for
  them on your keyboard layout), Switch Tabs ⌃⇥ and ⌃⇧⇥, Back and Forward ⌘← and ⌘→ (in Finder
  and a few more apps the keys of their menu, see [Buttons and keys](#buttons-and-keys)), Volume
  the volume keys of an Apple keyboard. Switch Desktops in steps sends the keys that
  "Move left a space" and "Move right a space" have in System Settings › Keyboard ›
  Keyboard Shortcuts › Mission Control, so the two must be switched on there: with one
  off nothing is sent that way, and a note says where to switch it on. Follow the wheel
  does not need them, nor do the steps with a "Switching speed" of Scrollio's own
  (Gestures › Desktops, see [Mouse gestures](#mouse-gestures)).
- Reverse direction, one switch for each action: the box shows the chosen action's, and
  each action keeps its own (Volume can be turned around without Switch Desktops). For
  Scroll Sideways it turns the wheel around on top of Scrolling's "Reverse wheel
  direction" with "Reverse sideways scrolling too" (or an app's own): with both on the
  wheel scrolls sideways the way macOS turns it. The
  one "Swap direction" of 1.0.5 and before gives every action its value; 1.0.5 reads the
  chosen action's.
- Switch Desktops goes in steps: the first desktop after a short turn, each further one
  after a little more, so one long roll moves several. At most one desktop comes each
  quarter of a second, and after the hand stops at most one more. Taking the wheel again
  within 0.6 s goes on with the same roll: what the stroke before had turned still counts.
- Back and Forward: one stroke is one page, a hard flick too (at speed 1, up to 18
  events of the wheel in one go); a second stroke after a pause of a quarter of a second
  is a second page.
- Follow the wheel, for Switch Desktops (off by default): instead of steps the desktops
  slide with the wheel like a trackpad swipe, as Gestures' "Follow the hand". One swipe
  goes one desktop at most; turned on past a full desktop it ends there, and once macOS
  has switched the next swipe begins with what was turned meanwhile, so one long roll
  moves several desktops, as quick trackpad swipes do. A swipe at a full desktop also
  ends when the wheel stops for a moment (0.15 s); one that went part of the way settles
  when the wheel rests (about half a second): half a desktop or more goes on to the next
  one, less goes back. No swipe begins while the last one settles. Each desktop is shown
  for a moment (0.15 s) before the next one comes, and after a switch the next swipe
  begins once the wheel has turned half a desktop more, so the tail of a roll does not
  make the next desktop peek in and slide away. At the first or the last desktop (macOS
  did not switch within 0.2 s) the wheel stops trying that way for that turn; turn back,
  or rest, and it follows again. A swipe that ends within 0.7 s of such a bounce, or of a
  swipe that slid back, is given a second for its switch: macOS says it later while it
  still draws the one before, and the wheel is not held up that way for it.
  While a gesture's swipe runs the wheel waits; a gesture that starts one sideways takes
  over, and one that would open Mission Control, Show Desktop or Apps with the hand runs
  that action once instead (see [Mouse gestures](#mouse-gestures)); the wheel's slide
  finishes by itself.
  Where macOS cannot be sent a swipe, the desktops go in steps.
- For every action but Scroll Sideways, a small tick of the wheel, or a pair of them
  (where the thumb lets go of it or takes it again), does nothing on its own: the ticks
  that way count once they make half a line or a third comes, within 0.45 s of the
  first; one the other way drops them, and so does that time. So ticks of a tenth of a
  line that come more than about a quarter of a second apart do nothing: a turn that
  slow has to be a little quicker to count. A deliberate turn back acts a tick or two
  later. Small ticks that count this way are one step at most, at any speed.
- Speed, one for each action, as Reverse direction: how far a sideways scroll goes, how
  little of a turn each step needs, or how far a turn slides the desktop (Switch Desktops
  has one speed, for its steps and for Follow the wheel). The box shows the chosen
  action's, and each action keeps its own: Switch Desktops can be slowed down without
  shortening a sideways scroll. A new installation has 1.0× for each. It is written as
  every speed in Settings: "1.0×", "1.25×". The one Speed of 1.0.5 and before gives every
  action its value, so the wheel turns as it did until you move a slider; so does a
  settings file from before. 1.0.5 reads the chosen action's speed, and after you go back
  to it that one speed is the wheel's again, whatever its action; the other actions'
  speeds stay stored until 1.0.5 saves the thumb wheel (a change of it there, or an
  import), which drops them: every action then has that one speed here too.
- With Shift held a turn of the thumb wheel is not the thumb wheel's: macOS sends the
  main wheel's turns sideways then, the two cannot be told apart, and the turn scrolls
  sideways as the main wheel does with Shift, whatever the action.
- While Scrollio is paused, or has no Accessibility access, the thumb wheel does what
  the mouse does by itself: it scrolls sideways.
- The Thumb wheel row's menu in Buttons ends with "Show in Scrolling", which opens
  Scrolling › Thumb wheel (on an app's Buttons part "Show in Safari › Scrolling": the app's
  Scrolling part).
- An app can have all of them of its own, on its page in Apps, where the wheel is the
  same as in the panes: the Scrolling part has the Thumb wheel box, and the Buttons part
  a Thumb wheel row whose action is the box's action. Its settings count while the app
  is in front (not the one under the pointer: the keys of Zoom, Switch Tabs and Back and
  Forward go to it); a turn keeps them until the wheel rests, whatever comes to the
  front meanwhile. While Scrollio's own Settings are in front, the wheel does what the
  panes say.
- Each action's Speed and Reverse direction, and Follow the wheel, are scroll settings of
  the app: they are its own while "Scrolling in Figma" on its page is Own Settings or
  Left to macOS (they start as what the wheel did in the app at that moment, every
  action's, and stay for later with Same as Scrolling). The Scrolling part shows its settings, the Thumb wheel box among them, only
  then: with Same as Scrolling it is the pop-up alone, as the Gestures and Shortcut Ring
  parts are with their switches. With Left to macOS the box is all that shows, without
  its Speed while the action is Scroll Sideways (that speed applies to a smoothed wheel
  only; the other actions use it). An app whose own settings date from before keeps the
  speed and directions of Scrolling › Thumb wheel until you change them on its page.
  "Show in Figma › Scrolling" of the app's Buttons part shows the Scrolling part either way:
  with Same as Scrolling it is the pop-up that gives the app its own.
- The action is the app's own whatever the pop-up says: choose it in the Scrolling
  part's box (with Own Settings or Left to macOS), or, either way, with "+" of the
  Buttons part, which offers "Thumb wheel" while the connected mouse has one (an MX
  Master 4, 3, 3S or 2S). The new row starts with what the wheel does in other apps. Without
  speeds of its own (with Same as Scrolling, or own settings that date from before), an
  app's action runs at the speed and direction Scrolling › Thumb wheel has for that
  action, whatever the wheel does in other apps. "−", or "Same as
  Other Apps (…)" at the top of the row's menu, gives the action back to Buttons; Edit ›
  Undo takes it again.
- "Copy from Scrolling" of the app's Scrolling part (there with Own Settings) gives the
  wheel every action's speed and reversing, and the desktops, of Scrolling › Thumb wheel
  there, and the action of every app again; "Remove All Buttons" of its Buttons part
  takes the action away too. "Reset to Defaults" in Scrolling puts every action's speed
  back to 1.0×, not only the one shown; Undo brings each back.

## Logitech MX mice

The Mouse pane shows a connected Logitech mouse's battery and, on mice that support them,
its settings:

- Sensor: Pointer speed (DPI), a step every 200 from 400 to 4000.
- Scroll wheel: Wheel mode (SmartShift, Ratchet or Free-spin), SmartShift sensitivity,
  Click firmness and, on mice whose wheel has such a mode, High-resolution wheel (Beta):
  the page follows small turns of the wheel, and one click scrolls as far as before.
  You notice it most with Feel set to Direct or Quick, where the page glides least.
  Trackpad-style scrolling, scrolling that is not smoothed, Shift with the wheel, and the
  zoom macOS makes while you hold a key (System Settings › Accessibility › Zoom) count
  whole clicks. It is off until you turn it on, and it stays off while two mice are
  connected to one receiver, or two receivers of one model to the Mac: macOS does not tell
  their wheels apart.
- Haptics (MX Master 4): Haptic feedback and its strength, and how hard the thumb panel
  must be pressed.

Scrollio writes these settings to the mouse only while "Let Scrollio manage this mouse"
is on, and then only the values you set that the mouse does not already have, again each
time it connects. While the switch is off, the pane shows what the mouse reports. Do not
run Logi Options+ at the same time.

While Logi Options+, the older Logitech Options or Logitech G HUB runs and a Logitech
mouse or receiver is connected, the Mouse and the Buttons pane say so under the mouse's
card, with an orange sign: "Logi Options+ can take a Logitech mouse's buttons, even after
you quit it. Turn it off in System Settings › General › Login Items & Extensions and
restart your Mac." This does not wait until Scrollio has recognized the mouse. It is not
said for a receiver that surely has only a keyboard, say, paired with it.
Such an app takes the same buttons and writes the same settings, so the two take them from
each other. It counts as running while its app or its background agent runs: the agent
that drives the mouse starts at login, keeps running when you quit the app, and comes back
when you end it in Activity Monitor.
To stop it, turn it off under System Settings › General › Login Items & Extensions, in the
list of apps that run in the background ("Background App Activity" on macOS 27, "App
Background Activity" on macOS 26, "Allow in the Background" before), and restart the Mac,
or remove it with Logitech's uninstaller. To go on using it for a mouse, leave that mouse
to macOS under Mouse › Mice: Scrollio then keeps its hands off it, and the line goes.
When you record a button with "+" (or under Gestures, Shortcut Ring, Scrolling or an app)
and nothing arrives for three seconds while such an app runs, the recorder says "Nothing
happens? Logi Options+ may be taking this button in the background."
Scrollio never quits, starts or changes such an app. The `logi` log says what Scrollio
found when it starts to look (at launch, on Resume, after a sleep), and once when one of
these apps starts or stops running.

Apart from those settings, and whatever that switch says:

- For a Logitech-only button that has an action, and for a gesture button the mouse
  tracks itself, Scrollio asks the mouse to send that button to Scrollio, and gives it
  back when Scrollio pauses or quits, and when the mouse is left to macOS (Mouse › Mice).
  A button that only an app gives an action, or that
  an app sets to "Default", is taken or given back as that app comes to or leaves the
  front (so is the mouse's tracking of a gesture button). A button Scrollio has that is
  down stays with Scrollio until it is up; one that is down while the mouse handles it
  can be taken in the middle of its press, and the app's own action may then run without
  a new press, or macOS may not get its release.
- Scrollio checks which buttons the mouse sends it when Settings opens, when Buttons
  comes forward (at most every 10 seconds) and when the mouse connects. A button the
  mouse did not take, or has let go of, is asked for again then, and once more a few
  seconds later. Until the mouse takes it, the button does what it does without
  Scrollio; a button the mouse keeps refusing is asked for again at each check, and the
  `logi` log says so after the third time in a row. On a receiver with two mice a check
  reads one of them; the other is checked when it connects again.
- While you record a button in the Buttons pane, Scrollio asks the mouse for every
  button it can send (never the left or the right one), so that it can tell which one
  you press, and gives them back when the recording ends.
- Over Bluetooth the middle, Back and Forward buttons arrive as ordinary mouse buttons,
  and Scrollio does not ask the mouse for them. When a button set that way has an action
  (or is a key of Scrolling › While you hold a key) and the mouse still sends it to
  another app, or to one that was quit, Scrollio tells the mouse to send it as an ordinary
  button again.
- A wheel whose high-resolution mode Scrollio used gets its ordinary mode back when
  Scrollio pauses or quits, when the mouse is left to macOS, when you turn that switch or
  High-resolution wheel off, when a second mouse connects to the same receiver, and before
  a Logitech action moves the mouse to another computer. A mouse that is asleep or out of
  reach then gets it back when it connects while Scrollio runs. macOS does not know the
  mode: without Scrollio such a wheel scrolls many times too far.
- A Logitech action changes the mouse when its button, key or gesture runs it.
- The pulse of a gesture or of the Shortcut Ring plays on the mouse and can switch its
  haptics on, unless Haptic feedback is turned off.
- The mouse plays one pulse as a sample when you let go of the haptic strength slider,
  unless its haptics are off. The pulse changes no setting.

A value written to the mouse is stored in the mouse: it stays after Scrollio quits or is
removed. The high-resolution mode of the wheel is the exception (see above). If a Logitech
button stops working after Scrollio crashed or was force quit, switch the mouse off and on.

Logitech mice work over a Logitech receiver (Bolt or Unifying) or Bluetooth. A low
battery gets one notice at 10 % and one at 5 %, and its percentage stands next to the
menu bar icon until the mouse charges. With two mice on one receiver, the Logitech buttons
of both work, while the settings, the battery and the haptics are those of one of them.
When that one is switched off or out of range, the other takes its place.

Under the Logitech mouse's settings (without one, right under the card on top) come
"Mice" (see [Mice](#mice)), then "All mice (macOS)": two macOS settings for every mouse,
"Tracking speed" and "Pointer acceleration", as in System Settings › Mouse. Scrollio
changes them only when you move those controls. The pane ends with "Precise Pointer":
"Speed while held", how fast the pointer moves while a button or key set to
[Precise Pointer](#buttons-and-keys) is held (10 to 80 % in steps of 5, 30 % unless you
change it), Scrollio's own setting for every mouse, which a settings file holds.

### Mice

"Mice", between the Logitech mouse's settings and "All mice (macOS)", lists the mice that
are connected, each with "Use Scrollio" (what every mouse gets until you choose) or "Left
to macOS". A mouse left to macOS scrolls the way macOS does, not smoothed and not
reversed, and its buttons do what macOS does with them: no action, gesture or Shortcut
Ring of Scrollio's, and no scroll key ("Scroll faster" and the others) held with them. A
Logitech mouse left to macOS also gets back every button Scrollio had; Scrollio writes
nothing to it, and neither its settings nor its battery show in Scrollio: Logi Options+
can have it. The other mice work as before.

- Trackpads, the Magic Mouse and drawing tablets are not listed. The scrolling of a
  trackpad and of the Magic Mouse Scrollio leaves to macOS anyway. A Logitech keyboard over
  Bluetooth is not listed either, though some tell macOS that they are a mouse too; one you
  left to macOS in an earlier version stays listed.
- A mouse is told apart by its maker's and its model's number, and its serial number;
  without one, by its name. The same mouse over a Logitech receiver and over Bluetooth is
  two mice. Every mouse paired with one Logitech receiver is one: macOS cannot tell their
  events apart, so the list names the receiver ("USB Receiver").
- Two mice of the same model without a serial number share their choice.
- A mouse left to macOS that is not connected is listed dimmed, with "Forget": forgotten,
  it uses Scrollio again when it is back.
- What a program posts (a remote desktop, another mouse tool, Logi Options+'s own
  actions) comes from no mouse, and Scrollio takes it as before.
- The choice stays on this Mac: a settings file does not hold it.

Scrollio reads which mice are connected from macOS's list of devices, without opening
them, while it runs, and again when a mouse comes or goes.

## Menu bar

- The menu lists each Logitech mouse's battery (a click opens Settings › Mouse), then
  "Smooth Scrolling in …" for the app in front, "Settings for …" (the app's page in
  Apps, or a line there that offers to add it: "Safari isn't on the list." with "Add
  Safari", or with "Add" when the name is too long to be read in both; also while
  paused; never for Scrollio itself), "Pause Scrollio" and "Pause For" ("15 Minutes",
  "1 Hour"), then "Settings…"
  (and, in a copy that updates itself, "Check for Updates…"), then "Quit Scrollio". A
  pause stops everything and gives the Logitech mice their buttons back; it is not kept
  after Scrollio quits. "Pause
  Scrollio" lasts until "Resume Scrollio". A pause from "Pause For" ends by itself at the
  time the menu shows (a whole minute, never later than chosen; also checked after sleep
  and after a change of the clock) and then starts Scrollio as Resume does, without a
  window, a notice or a sound. With Option
  held the menu also lists Logitech Diagnostics, a developer window with the HID++
  details of the connected mice. In the released app it only reads.
- While Scrollio does not work, and only then, the menu starts with a title that says so
  and the way out under it: "Scrollio is paused" (or "Scrollio is paused until 14:30",
  the local time) with "Resume Scrollio"; "Scrollio needs
  Accessibility access" with "Allow Accessibility Access…"; "Scrollio couldn't start and
  is trying again" with "Try Again Now" (or, while an event tap is kept off for up to a
  minute and comes back by itself, with the pause items alone); "Scrollio can't
  control apps" with "Open Accessibility Settings…" and the pause items (macOS does
  not let Scrollio post events, while the access may still show as allowed: scrolling
  goes through unsmoothed, and shortcuts from buttons, gestures and the Shortcut Ring
  may not reach apps. Read when Scrollio starts and after a wake, every few seconds
  while it runs, and when the Accessibility list changes. The item's tooltip and
  General say what to do: pause Scrollio first, as removing it from Privacy & Security ›
  Accessibility while it runs can stop the mouse and keyboard, then remove it with −
  and add it again. This usually brings the right back; if the title stays, quit
  Scrollio and open it again); "Smooth scrolling has stopped: reopen Scrollio" with the
  pause items (three display links in a row sent no frame; the wheel goes through
  unsmoothed; quit and reopen Scrollio. The first frame ends it).
- On macOS 27.3 and later the menu, General and the Welcome Guide name the permission as
  macOS does there, System & App Protection Override ("Scrollio needs System & App
  Protection Override" with "Allow System & App Protection Override…"; "Open System
  Settings…" for "can't control apps", whose line then says to quit and reopen
  Scrollio first), and give its steps: + below the list, Override System Protections,
  the warnings, the password. Scrollio allowed with "Choose Apps", for some apps only,
  counts as not allowed (it would see the wheel in those apps alone and could send no
  event): the Welcome Guide and General say "Allowed for some apps only" and how to
  allow all apps, and the `app` log says why Scrollio does not start. A change from all
  apps to some stops Scrollio as a removal does.
- The icon is dimmed in the same five cases; its tooltip says which.
- General says the same under its card, always: "Scrollio is on" with "Pause" (until
  you resume), or the
  menu's title with "Resume", "Try Again Now" (with "Pause" while an event tap is kept
  off and comes back by itself, as in the menu, and for "can't control apps",
  with a line that says what to do; Permissions then shows its own "Open System
  Settings"; and for "Smooth scrolling has stopped", with a line that says to quit and reopen
  Scrollio) or, for the access, "Open System Settings". The Welcome Guide does not
  say "Allowed" alone then either: its Accessibility step says the same with an orange
  sign, and its sample page "Not smoothed: Scrollio can't control apps" (while
  smooth scrolling has stopped: "Allowed, but smooth scrolling has stopped" and "Not
  smoothed: reopen Scrollio").
- The icon can be hidden (General › Show in menu bar). Opening Scrollio again then shows
  its settings, or the Welcome Guide while Accessibility access is missing.
- General also has "Open at login", the state of the Accessibility access (without it
  "Not allowed." with an orange sign; the way to System Settings is the row under the
  card's, the one "Open System Settings" on the pane), the [updates](#updates) and the
  [settings file](#settings-file). A second row, "Input Monitoring", shows only while
  macOS has Scrollio switched off in that list although it has the access (keys then do
  nothing and no Logitech mouse is recognized); Mouse, Buttons and the Welcome Guide's
  permission step say it too. Most people never see it
  ([Troubleshooting](troubleshooting.md#keys-do-nothing-or-a-logitech-mouse-is-not-recognized-although-general-says-allowed)).
- The Welcome Guide (at the first launch, and General › Welcome Guide) has one more step,
  "Coming from Logi Options+?", on a Mac with settings of that app: "Import…" brings them
  over as General does ([From Logi Options+](#from-logi-options)), and "Continue" goes on
  without it. It ends with
  "Scrollio is ready": "Open at login" and three rows that lead on, each with the
  sidebar's symbol and a line, to Buttons ("Give any button its own action."), Gestures
  ("Hold a button and move the mouse.") and Shortcut Ring ("Eight shortcuts around the
  pointer."). A click on a row finishes the guide and opens Settings on that pane;
  "Done" finishes it where you are. With the menu bar icon hidden the step says how to
  reach Settings later: open Scrollio again.
- Scrollio stops while the Mac sleeps or another user has it, and starts again when you
  are back.
- When its event handling starts (at launch once Accessibility access is there, on
  Resume) and whenever Mos starts later while it runs, Scrollio quits a running Mos and
  says so with a notice: two apps would both handle the same mouse events. While Scrollio
  is paused or still waits for the access, Mos is left running. Mos's settings are not
  read.
- Scrollio's notices stay on screen as long as their text takes to read (3 to 10
  seconds) and wait while the pointer is over them. Dragged somewhere else, a notice
  stays there and the next ones come up there too; a double-click on a notice puts them
  back to their usual place, near the top of the display the pointer is on. With Reduce
  Motion on (System Settings › Accessibility) they do not slide.

## Settings window

- While a window of Scrollio is open, the menu bar has a View menu. ⌘1 to ⌘7 show
  Scrolling, Buttons, Gestures, Shortcut Ring, Mouse, Apps and General, each at its top
  (Apps on its list); the one on show is ticked. With no Settings window open they open
  it there.
- Back (⌘[) and Forward (⌘]) go through the places the window showed: the panes, and
  the apps' pages in Apps. Back on an app's page is always the list of apps, as the title
  bar's button, Esc and the page's own ⌘[, and Forward opens the page again; after a jump
  to an app's page from another pane, the second Back is that pane. A page whose app
  left the list is passed over. A held key goes one place.
- The places are kept in memory for as long as the window is open: nothing of them is
  stored or goes into a settings file, and a new window starts where it opens.
- Back and Forward work while the Settings window has the keyboard. While one of its
  sheets or popovers has it, or an alert is open, the whole menu is dimmed.

## Settings file

General › Settings file saves all your settings to one file and loads them from one: to
move to another Mac, to keep a copy, or to pass a setup on.

- "Export…" writes one JSON file ("Scrollio Settings 2026-11-12.json") that any text
  editor opens. It holds what you set in Scrollio's panes: the scroll settings and the
  thumb wheel, the buttons and keys with their actions, the gestures, what the
  Shortcut Ring holds, the apps with their own settings (an app's own buttons, gestures and ring among them) and "Change scrolling only in these apps", the Logitech values,
  Precise Pointer's speed, the desktops' switching speed, and "Show in menu bar".
- It does not hold, and an import never changes: "Let Scrollio manage this mouse" (it
  stays as it is on each Mac: the Logitech values of a file are imported, but they are
  written to a mouse only where that switch is on), "Open at login", the Welcome Guide's
  progress, the update switches, which mice are left to macOS (Mouse › Mice), and the
  two macOS settings of the Mouse pane ("Tracking speed" and "Pointer acceleration" are
  macOS's own).
- What Scrollio asks of a Logitech mouse whatever that switch says (see
  [Logitech MX mice](#logitech-mx-mice)) follows the imported settings as it follows
  yours: a Logitech button that has an action in the file is asked of the mouse, and a
  Logitech action of the file runs on the mouse when its button, key or gesture is used.
- "Import…" reads a file and shows what it holds before anything changes: which
  settings, how many apps, and every button and key with what it will do, in the words
  of the Buttons pane, with the gesture directions and the places of the Shortcut Ring
  (and of a button's own gestures, and of each app's own gestures and ring) whose action
  is not the default one, and each app's own thumb wheel action; a button's or an app's
  own gestures in use with only the default actions, or an app's with “Invert left and
  right” on, have a line too. A button's own gestures are named with the button, and what
  is an app's own with the app (by its file,
  where it runs; an app that moved is found only under that same file name). A recorded keyboard
  shortcut that the file gives a name is listed by its keys, with the name after them. For buttons, keys and places of a ring that open an app, a file or
  a web address, or run a script or a shortcut of the Shortcuts app, a box of its own
  lists each one's whole path and arguments, whole address or shortcut's name. Read those lists when the file is not
  your own: an action starts at a press of its button. Unless the file gives no button
  or key an action and leaves the gestures (an app's own left and right too) and every
  ring as they are by default, Return presses "Cancel". Importing itself starts nothing.
- An import replaces the kinds of settings the file holds and leaves the others as they
  are; a file made by "Export…" holds them all. (A file from a version before the
  Shortcut Ring leaves your ring as it is.) The new settings are in effect at once.
- The settings from before each import are kept, the last five (the same settings
  never twice), as settings files named by their time (UTC) in
  `~/Library/Application Support/com.nikklemenc.Scrollio/Settings Backups`.
  "Restore…" appears under the row and lists them by their date and time, newest first,
  then "Show in Finder": the one you choose comes back through the same sheet.
- A file that is not a Scrollio settings file, is damaged, is larger than 16 MB, holds
  more than 1000 buttons and keys or 1000 apps, or was saved in a newer format than
  this version reads, changes nothing; the sheet says which.
- From a file that is read, an import takes only what this version understands:
  entries it cannot read and actions it does not run are left out, and numbers of
  Scrolling outside what the panes can set are corrected; the sheet says how many of
  each. Entries a newer version of Scrollio had stored on this Mac (if you went back to an
  older version) go with the settings a file replaces.
  "Restore…" brings back your own settings, and all of them: also such entries, as they
  were stored, and the sheet says how many. (An action this version does not know reads
  "Unknown action" there and does nothing.)
- Version 1.0.5 imports a file this version exported and leaves out what it does not
  know without saying so (every name and icon, each app's own gestures, Shortcut Ring
  and thumb wheel, and each thumb wheel action's own direction and "Follow the wheel";
  its sheet counts only a gesture that sends recorded keys), so keep the file: imported
  into this version again, it brings them back.

### From Logi Options+

On a Mac with settings of Logi Options+, General has one more row, "Settings from Logi
Options+". Its "Import…" reads them and shows what comes over before anything changes. (The
row also shows after Logi Options+ was removed, as long as its settings are still there, in
`~/Library/Application Support/LogiOptionsPlus` and, for the rings,
`~/Library/Application Support/Logi/LogiPluginService`.) The Welcome Guide has the same row on a step
of its own, "Coming from Logi Options+?", after the permission, with a picture of your rings
when there are any; everything below holds for both.

- What comes over: the actions of the buttons, the gestures of the gesture button (and
  those of a second button, as its own when they differ), the thumb wheel's action, the
  pointer speed (on MX Master 2S, 3, 3S and 4 and MX Anywhere 2S, 3 and 3S), the wheel mode,
  the SmartShift sensitivity and the click firmness, and for each app what you set
  differently there. The Actions Ring button opens the
  [Shortcut Ring](#shortcut-ring), "Pan" becomes Drag to Scroll, and App Exposé and Look
  Up come over as the keys macOS has for them, ⌃↓ and ⌃⌘D (where you changed one of them in
  System Settings, record yours instead).
- What your Actions Rings hold comes over too, the one for every app and those of single apps:
  the sheet shows each under "Rings", drawn as it will be, with a check box. A ring is chosen
  from the start only where Scrollio still has the ring it starts with and nothing opens it
  yet, or where the app has none of its own; choose any other to replace the one you use here. The places stay where
  they are. A key combination stays the keys it was, with the name you gave it (up to 24
  characters of it): ⌘Space you called "Raycast" is not Spotlight here. It becomes the action
  Scrollio lists for these keys only with that action's own name, or without a name where the
  keys do the same in every app (Copy, Undo, Find, Lock Screen …), and only while that action
  sends just these keys, also for macOS shortcuts you changed in System Settings. ⌘N without a
  name stays ⌘N. An app, a file
  or a web address is opened as before, but without the name you gave it: Scrollio shows its
  own. Play/Pause, the volume, the brightness, the tracks, the previous app, Finder, System
  Settings and Activity Monitor are the same here. A folder, an action with several steps, text or an AI prompt, an
  AppleScript, Easy-Switch and the actions of Logitech's plugins have no counterpart: their
  places stay empty and are named, and so does one that opens something that is not on this
  Mac. (A file in your own folders or on another disk comes over even when it is gone: Scrollio
  does not look there, because macOS could ask you for permission.) The ring of an app goes to the app with its identifier (of several copies, the one macOS
  opens) or, where Logi Options+ has only a name, to the one app of that name; when Scrollio
  cannot tell which app it is, the sheet says so. It also says when nothing opens the ring yet.
  Icons do not come over. The ring Logi Options+ comes with is not offered while you have
  changed nothing in it; the sheet says so when a button for the ring comes over.
- Of an app that is on your list already an import keeps everything it brings nothing for: how
  it scrolls, its other buttons, its gestures and its thumb wheel. Its ring is replaced only
  when you choose the one from Logi Options+: then all eight places with their colors are the
  new ones, and "Freeze pointer while the ring is held open" stays as it was.
- What does not, the sheet lists under "Not brought over": Smart Actions, text to type,
  "Do Nothing", what Scrollio has no action for, and apps that are not on this Mac. Scroll direction and speed, haptics, keyboards and Flow are not looked
  at: Scrollio's Scrolling has settings of its own.
- What the mouse does by itself is not brought over: a middle click, Back and Forward set to
  the plain mouse buttons 4 and 5, a thumb wheel that scrolls, SmartShift as it came.
- What Logi Options+ does by itself ends when you stop it, so it comes over too, but only to a
  button that has no action in Scrollio: Back and Forward on their own buttons (Logi Options+
  sends a swipe for them; without it they are ordinary mouse buttons, which Safari ignores),
  its gestures on the gesture button, and the Actions Ring on the button MX Master 4 has for
  it. If you had set up Gestures in Scrollio, the gestures Logi Options+ comes with do not
  replace them: the gesture button runs yours.
- Scrollio's Back and Forward press the keys described under [Buttons and
  keys](#buttons-and-keys): ⌘← and ⌘→, and in Finder and a few more apps those of their menu.
- What is set in Logi Options+ replaces the same thing in Scrollio: the action of a button, the
  directions of the gestures, the thumb wheel's action, a value of the mouse. The sheet names
  every change and what it replaces ("Back button: Lock Screen, instead of Find"). Every other
  button, key and app stays as it is, also the Double Click and Hold of that button, the other
  settings of an app on your list, a ring you do not choose, and what a newer version of Scrollio had stored. The
  Gestures mode changes from "Follow the hand" to one action per hold where Left or Right got
  an action other than moving between desktops, and "Invert left and right" goes off, so that
  every direction runs what it ran before; the sheet says that too.
- With "Change scrolling only in these apps" on, an app the import adds to your list scrolls as
  before: its scrolling is set to "Left to macOS".
- One mouse at a time: Scrollio's buttons are the same for every mouse. With settings for
  several mice the sheet has a pop-up; it starts with the mouse you set up the most.
- The SmartShift sensitivity gets another number, because the two apps count differently; the
  wheel should behave about the same. Pointer speed and the wheel's values reach the mouse
  only while "Let Scrollio manage this mouse" is on; the import never turns it on.
- The sheet, the settings kept from before and "Restore…" are the ones of a settings file. What
  Logi Options+ opens is opened as Finder opens it: most files with their app, but a
  `.command` file runs in Terminal, and an address can run a shortcut. The sheet lists all of
  it before anything changes.
- Stop or remove Logi Options+ afterwards: while it runs it takes the same buttons, and to
  quit it is not enough (how to stop it is under [Logitech MX mice](#logitech-mx-mice)).
  Its own settings are only read, never changed.

## Updates

A released Scrollio (the one from the disk image) updates itself, with
[Sparkle](https://sparkle-project.org). Version 1.0.0 cannot do this yet: from 1.0.0,
get the next version by hand, once.

- On its second launch Scrollio asks once whether it may check for updates
  automatically. Afterwards the answer is two switches under General › Updates: "Check
  for updates automatically" (once a day) and "Install updates automatically" (a new
  version is downloaded in the background and installed the next time Scrollio quits,
  for example when the Mac restarts). "Check Now" there, and "Check for Updates…" in
  the menu bar menu and in the Scrollio menu, ask at once; when there is nothing newer,
  or the check failed, the alert every Mac app shows says so ("You're up to date!",
  with OK), in front and on the Space you are in. Scrollio goes on working behind it.
- When a check you asked for finds a version, a window says what is new and offers to
  install it. It opens where you are, over a full-screen app too, and so do the
  download and "Ready to Install" after it. If you leave it unanswered and go
  elsewhere, Scrollio sits in the Dock until you answer, so that ⌘Tab and the Dock find
  the window again.
- When the daily check finds a version, no window opens and nothing comes to the front:
  Scrollio goes into the Dock with a badge, its menu bar menu starts with "Update to
  Scrollio …" and General names the version. The window opens when you come to Scrollio
  (its Dock icon, ⌘Tab, its settings) or choose that menu item, which opens it where
  you are.
- With "Install updates automatically" on, a downloaded version waits until Scrollio
  quits, and says so meanwhile: the menu bar menu starts with "Restart Scrollio to
  Update to …" and General says that it is ready to install, with "Restart…". Both open a
  window with what is new, "Install and Relaunch" and "Install on Quit"; Scrollio never
  restarts by itself. After a week it is offered again like a version the daily check
  found.
- An update is installed only when its disk image carries a signature made with
  Scrollio's update key (or, should that key ever be replaced, the signature of the
  same Developer ID as the installed app), and that is checked before the image is
  opened. The app in it is signed with that Developer ID and notarized, like the
  download. macOS keeps the Accessibility permission across an update.
- Installed with [Homebrew](../README.md#install), Scrollio updates itself in the same
  way, and `brew upgrade` brings a new version too: it quits Scrollio, replaces it and
  opens it again. When Scrollio updated itself first, Homebrew leaves it as it is. With a
  Scrollio already in Applications the install command stops ("It seems there is already
  an App"). To hand it to Homebrew, quit Scrollio, move it to the Trash and run the
  command again; your settings stay.
- A check asks GitHub for one small file that names the newest version. What that
  request shows is under [Privacy](privacy.md#privacy).
- A copy built from source does not update itself and asks nobody; neither does a copy
  that runs from the disk image, or one whose updater did not start (its line has "Open"
  for the GitHub page). General › Updates says which, and "Check for Updates…" in the
  Scrollio menu opens it there and VoiceOver reads why; the menu bar menu then has no
  such item.

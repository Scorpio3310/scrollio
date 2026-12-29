# Security

Scrollio holds the Accessibility permission (on macOS 27.3 and later listed as System &
App Protection Override): it receives the mouse's and the keyboard's events and can post
events of its own. A weakness in such an app matters more than in most.

## Reporting a problem

Please report it privately, not in a public issue. On Scrollio's GitHub page open the
**Security** tab and choose **Report a vulnerability**
(<https://github.com/Scorpio3310/scrollio/security/advisories/new>). If that button is not
there, open an issue that says only that you have a security report, without any detail,
and you will be asked how to pass it on.

Say what you found, in which version (General shows the version, the build and the
commit), on which macOS, and how to make it happen.

Scrollio is one person's project. There is no bounty and no promised answer time; a
report is read, answered, and credited if you wish. Fixes go into the newest release only.

## What Scrollio can see and do

- With Accessibility access, scroll and mouse button events pass through Scrollio while
  it runs and is not paused. It changes scroll events (and, while "Reverse screen zoom"
  is on or a mouse has its wheel in the high-resolution mode, the zoom macOS makes of the
  wheel and a held key), takes the buttons and keys you gave an action, and posts the
  events those actions make. The four halves of Move & Resize also press the menu item of
  the app in front, or set the place and size of its window, through the same access
  ([docs/privacy.md](docs/privacy.md) says what they read).
- Key presses pass through Scrollio only while a key is bound to an action (in Buttons,
  or among an app's own buttons under Apps: then in every app, not only in that one, and
  until a key that started an action is up), while a button you hold stands for a
  modifier, while a Shortcut Ring is open (Esc closes it), while Auto Scroll is on (Esc
  ends it), or while you record a key in Settings. Otherwise it only listens to them,
  for the keys under Scrolling › While you hold a key, and cannot delay them. It keeps no record of what you type.
- A released copy updates itself with [Sparkle](https://sparkle-project.org), and that
  is its only use of the network: it asks GitHub for the file `appcast.xml` of the
  newest release (once a day if the user allowed it, and on "Check for Updates…") and
  downloads the disk image of an update from GitHub. There is no analytics and no crash
  reporter, and Sparkle's system profile is off. A copy built from source has no update
  feed and makes no network request.
- It talks to Logitech mice over HID++ (a Logitech receiver or Bluetooth). What it reads
  and what it writes is in `docs/features.md`, under "Logitech MX mice".
- The released app is signed with a Developer ID, notarized by Apple, runs with the
  hardened runtime without exceptions and has no entitlements. It is not sandboxed: a
  sandboxed app cannot change other apps' events, talk to the mouse or run your scripts.
- Eight things use macOS interfaces that are in no public header, each looked up by name
  while the app runs and left alone where it is missing. "Follow the hand", and the thumb
  wheel's "Follow the wheel", make the swipe between desktops with them, and "Up and
  Down follow the hand too" the motions that open Mission Control, Show Desktop and Apps
  (missing: the mode is not available, and the thumb wheel switches desktops in
  steps). A "Switching speed" of Scrollio's own (Gestures › Desktops) makes that same swipe
  by itself, and reads from the window server which desktops the display has and which is
  in use (missing: the setting is not shown, and the shortcut of macOS is pressed). Mission Control
  and Show Desktop ask the Dock through `CoreDockSendNotification` (missing: they are
  sent as key presses). "Trackpad-style scrolling (Beta)" takes the wheel's
  hardware record off the events it sends, on macOS 27 and later (missing: the wheel
  scrolls as with the switch off). "High-resolution wheel (Beta)" reads that record of the
  events of a wheel in its high-resolution mode, for how far it turned (missing: the mode
  is not switched on). "Next Window" asks the window server through
  `CGSGetSymbolicHotKeyValue` which keys macOS has for its own shortcut while you have not
  changed it (missing: it presses the key of ⌘`). Starting a script (see below) uses one
  function more. And with "Up and
  Down follow the hand too" Scrollio listens, through the public accessibility
  interface, to four notifications of the Dock and of the window manager whose names
  are in no public header (that Mission Control, an app's windows or the desktop is
  shown, and that the view was left); where they are not posted, Scrollio goes by what
  it opened itself and by a click.
- Three values are read that no public header names. While a mouse is left to macOS (Mouse
  › Mice), Scrollio reads from each wheel event and from each press and release of an
  extra button which device sent it (field 87 of the event); where macOS does not fill it
  in, Scrollio takes the event as any other mouse's. While a wheel is in its high-resolution
  mode it reads the same from each wheel event, also from those macOS zooms the screen
  with. While Zoom is held, by its key or a button, it reads from each wheel event whether
  macOS turned it round for Natural scrolling (field 137), and so from an event of a
  high-resolution wheel that carries no distance. And before a half of Move & Resize sets
  a window's place, it asks whether that window is in full screen (`AXFullScreen`).
- Zoom and Smart Zoom send the gesture events of a trackpad (two fingers that spread or
  close, and their double-tap), whose type and fields are in no public header. An app that
  does not know them does nothing.

## How an update is trusted

- The feed (`appcast.xml`) only says which version is the newest and where its disk
  image is. The image must carry an EdDSA signature made with Scrollio's update key,
  whose public half is in the app (`SUPublicEDKey`), and it is checked before the image
  is opened (`SUVerifyUpdateBeforeExtraction`). Whoever controls the feed or the
  download, GitHub's account included, cannot make an installed copy install something
  else, and cannot make it go back to an older version.
- In place of that signature Sparkle also accepts a disk image signed with the same
  Developer ID as the installed app: that is how a lost update key is replaced. So the
  two things to guard are the update key and the Developer ID certificate, both on the
  author's Mac; neither is in this repository.
- The address of the feed is the one in the app's Info.plist. A `SUFeedURL` written into
  the preferences file is not used.
- The feed itself is not signed. What whoever controls it can do: keep an update away;
  show other release notes in the update window (Scrollio's own are a plain web page with
  pictures from its repository, but a feed can also send another page or point to one:
  scripts in it do not run, pictures and styles from the web do load); put a link in that window that opens a web page in the
  browser, and a "Learn More…" button that does the same in the alert that says the
  newest version does not run on this Mac (only http and https addresses; Scrollio
  leaves out the "Version History" button the feed could otherwise add to "You're up
  to date!"); call an update critical; and offer an older release that was properly
  signed, to copies older than it.
- With a check Sparkle can send a profile of the Mac. It is off, and Scrollio hands
  Sparkle an empty list of what such a profile may hold, so a switch planted in the
  preferences file sends nothing either.
- The app in an update is signed with the Developer ID and notarized like a download,
  and Sparkle's helper programs inside the app carry the same signature.
- `brew upgrade` is a second way to a new version, for a copy installed with Homebrew.
  Homebrew compares the disk image with the SHA-256 in the cask (the repository
  `Scorpio3310/homebrew-tap`), and macOS checks its notarization; the update key is not
  looked at. So this way trusts the author's GitHub account, as a first download does.

## What to know before you rely on it

- **A script a button runs is a program of its own.** A button or key, or a place of the
  Shortcut Ring, can open an app, a file or a web address, or run a script or a shortcut
  of the Shortcuts app. Scrollio starts the script so that macOS judges it by itself:
  it has none of Scrollio's permissions, not its Accessibility access either, and macOS
  asks for the script's own when it needs one. On a macOS without the function for this,
  the script runs as Scrollio's child, with Scrollio's permissions, and the `app` log
  says so. A shortcut is run the same way, by its name, with the Shortcuts app's tool
  (`/usr/bin/shortcuts run -- <name>`); what the shortcut may do is the Shortcuts app's
  to ask. An address is handed to the app macOS has for it, as a link you click is.
- **Scrollio's settings are an ordinary preferences file**
  (`~/Library/Preferences/com.nikklemenc.Scrollio.plist`). Any program that runs as you
  can change it, and with it what a button or a place of the Shortcut Ring opens or
  runs. What it plants there is then started at a press of that button, or when that
  place is chosen in the open ring: as you, like the program that planted it, and
  without Scrollio's Accessibility access (with the exception named above). Scrollio
  does not check a script before it runs it. A planted binding cannot hang on ordinary
  typing or clicking: a key runs an action only with ⌘, ⌥, ⌃ or ⇧ held or when it is an
  F-key, and the left and right mouse buttons never do. (The ring opens only at its own
  button or key, under the same rule; a click then runs one place of that ring and
  nothing else: the place that is lit while the button is held, the place the click is
  on in a ring left open.)
- **A settings file can give a button a script.** General › Settings file › Import…
  takes a JSON file that can hold everything the panes can set: buttons and keys that
  open an app, a file or a web address or run a script or a shortcut of the Shortcuts
  app, that press any key combination, that run a
  system action such as Move to Trash, or that run a Logitech action; places of the
  Shortcut Ring that do the first three; gesture directions (a button's own too) that
  press any key combination or run a system or a Logitech action; and all of these once
  more for each app on the list (an app's own buttons, ring and gestures). What Scrollio does about it:
  - It reads only a regular file of at most 16 MB with at most 1000 buttons and keys and
    1000 apps. It takes only the settings on its list (anything else in the file is
    ignored), only entries this version can read and only actions this version runs;
    the others are left out, not kept for a later version. Numbers of Scrolling are
    brought into the range the panes and the scroll engine work with. What is imported
    is what was understood, written by Scrollio's own code.
  - Before anything changes, a sheet shows what the file holds: every button and key
    with what it will do, in the words of the Buttons pane, and every gesture direction
    and place of the Shortcut Ring whose action is not the default one, an app's own
    with the app's name, a button's own gestures with the button's. For an action
    (of a button, a key or a place of the ring) that opens or runs something it
    also lists the whole path and the arguments (the whole address, the shortcut's
    name), and for an app the identifier by which macOS would find it when nothing is
    at the path. An app of the list may carry an identifier too, by which it is found
    after it moved: it counts only for an app whose file has the name the sheet shows,
    so a file cannot say "Notes" for buttons that run in Safari. Characters that draw nothing, are
    blank or turn the text around are written out, and a run of them is one short
    mark, so that no part of a path or an argument is out of sight. Letters that look
    like other letters are not told apart: read a path, do not glance at it. Unless the
    file gives no button or key an action and leaves the actions of the gestures and of
    the Shortcut Ring's places at their defaults, Return presses "Cancel".
  - Importing starts nothing. An imported action runs like any other, at a press of its
    button or key (or when its place is chosen in the open ring), under the rule above (a key only with ⌘, ⌥, ⌃ or ⇧ or as an F-key,
    never the left or right button), and a script is started as described above.
  - A file cannot switch on "Let Scrollio manage this mouse" or "Open at login", and
    cannot touch the updater's settings: none of them is read from a file. So the
    Logitech settings of a file (wheel modes, pointer speed, haptics) reach a mouse only
    where the user had already allowed Scrollio to write its settings.
  - Two things reach a Logitech mouse whatever that switch says, for an imported
    setting as for one made by hand, and an import can bring both: a Logitech button
    that gets an action (and a gesture button the mouse is to track) is asked of the
    mouse, and a Logitech action (switch the mouse to another computer, change the
    wheel mode or the pointer speed) writes to the mouse when its button, key or
    gesture is used. The sheet lists these actions with all the others.
  - An import only starts from that button in Settings. Scrollio registers no file type
    and opens no file by itself, so nothing outside Scrollio can start one.

  So: do not import a file from someone you do not trust without reading those lists.
  The settings from before an import are kept, and "Restore…" brings them back.
- **Settings of Logi Options+ are checked as a settings file is.** "Import…" of Settings from
  Logi Options+, in General and in the Welcome Guide, reads that app's database
  (`~/Library/Application Support/LogiOptionsPlus/settings.db`), which any program that runs
  as you can change (it could change Scrollio's own preferences just as well). Scrollio reads
  a copy, regular files of a limited size only, with fixed queries that end after two seconds
  at most, only from a table that stores its document (not from a view or a column the
  database computes), and refuses a document with more than 100 levels in one another. It
  makes a settings file of what it knows in it: that goes through the checks above, and the
  same sheet shows it, with every path and address and with every action it replaces, before
  anything changes (an app in the Applications folders by its name). Scrollio itself runs no
  script from there: a file is opened as a double-click in Finder opens it, as Logi Options+
  does it. So a `.command` file you had set there comes over and runs in Terminal when you
  choose it, and so does a shortcut that an address starts (`shortcuts://…`); the sheet lists
  them before the import and then speaks of a script or a shortcut in the box's title. What its
  Actions Ring holds is in other files
  (`~/Library/Application Support/Logi/LogiPluginService/Applications/Loupedeck72`), which
  go the same way: only regular files, no link is followed, with a limit for each, for all
  together and for the levels in one another; an AppleScript of a ring's own never comes over, and
  the sheet lists what the places of every ring would open, chosen or not.
- The settings from before an import are files in
  `~/Library/Application Support/com.nikklemenc.Scrollio/Settings Backups`. Like the
  preferences file, any program that runs as you can change them; a backup chosen with
  "Restore…" goes through the same sheet, with the same lists, before it is put in
  effect. It is taken as this Mac's own settings, not as a file from elsewhere: what this
  version does not know in it is kept as it is stored, for the version that knows it, and
  the sheet says how many entries that are.
- The debug build (`Scrollio Debug.app`) is a developer's tool. Its Scroll Monitor shows
  every scroll, button, pointer and modifier-key event while it is open. Do not hand a
  debug build to anyone as "Scrollio".

## Checking a download

A release is signed by team `8C592KLVN6` and notarized. The README, under
"Install" ("Check a download before you open it"), has the commands that show it. An
update that Scrollio installs itself is checked as described above; nothing has to be
compared by hand.

# Permissions and privacy

## Permissions

Scrollio asks for one permission: **Accessibility** (System Settings › Privacy &
Security › Accessibility). It needs it to receive the mouse's and the keyboard's events,
smooth the scrolling, run the actions of buttons, keys and gestures, and send the key
presses those actions make. Without it, no scroll, button or key event is changed. The
Welcome Guide leads you to the switch.

### macOS 27.3 and later

macOS 27.3 lists this permission as **System & App Protection Override** (System Settings
› Privacy & Security › System & App Protection Override), and the Welcome Guide, the menu
and General call it so there. The list has no switches: click + below it, choose Scrollio
and click **Override System Protections**. macOS then shows what such an app can do and
says "Your Mac will not be able to protect your data from Scrollio"; click OK on each
line, then "Allow System & App Protection Override", and enter your password. That is
how macOS 27.3 words this permission for every app that holds it; Scrollio uses it for
what this page describes and nothing else.

- **"Choose Apps" is not enough.** Allowed for some apps only, Scrollio would see the
  wheel in those apps alone, no button press, and macOS would not let it send any event,
  so nothing would be smoothed. Scrollio counts it as not allowed: the Welcome Guide and
  General say "Not allowed for all apps", and Scrollio does not start. To change it,
  select Scrollio in the list, remove it with −, and add it again with +, clicking
  Override System Protections, not Choose Apps.
- **The menu bar shows it.** While Scrollio runs, macOS shows an icon in the menu bar
  whose list says "Scrollio — Accessing keyboard and mouse". No app can hide it. The ⓘ
  next to Scrollio in the list has a "Live Activity" switch (it asks for your password):
  off, macOS no longer highlights the icon with a count, but the icon and its list stay.

With "Trackpad-style scrolling (Experimental)" on, the same permission is used to read a
little of another app, and only for a wheel scroll in an app that gets the one-touch form:
an app that is not known to be built on Chromium or on Firefox's engine, is not Safari or
DuckDuckGo, and is not one of the apps left alone by name. (An Electron app is no browser and is not
read; a WebKit browser other than those two, Orion for one, is read like any other app.)
While such a scroll runs, and for each wheel event it takes in at a page's end, Scrollio
asks that app which kind of element is under the pointer, which kinds its containers are
up to the first scroll area (never further than the window), and where that area's
vertical scroll bar stands. Only a bar that counts from 0 to 1 and is not disabled is
used: its maximum, where the app tells one, whether it is enabled, and every value are
checked. Where no bar is seen it asks the element under the pointer for its position
and size, once per display frame while the scroll runs, to see whether it moves with
the wheel. It reads no title, no text and no other value. It never asks macOS for the
permission by itself for this: where the access is missing, nothing is read.

For this the app itself (its application element) is asked one thing only: which element is
under the pointer. Chrome and Electron apps switch on their accessibility support when the
application is asked what it is, so Scrollio never asks that, in any app. And an app is
not looked at before Scrollio knows whether it is built on Chromium.

Dia and Arc (Chromium inside a program of their own; Scrollio knows such an app by the
engine in its bundle and the missing application class in its `Info.plist`) are read
too, with "In browsers" on: once per place the wheel is used at, and for the scrolls
over what is not a page. There is one more rule for them: no element is asked what it is
before it has shown a vertical scroll bar. The view that holds a web page would switch
on Chromium's accessibility support at that question. It is asked whether it has such a
bar (it has none), for its parent, how many children it has, where it is and how large,
and which window it is in; and the app is asked once more which element is 40 points
away. The scroll log keeps these as numbers.

With "In Mac apps" off, an app that is no browser is asked nothing at all; with "In
browsers" off, neither is a browser, Dia and Arc included.

Left Half, Right Half, Top Half and Bottom Half of Move & Resize use the same permission
too, when such an action runs and only in the app in front. Scrollio looks through that
app's menus for the item of Window › Move & Resize and presses it. It knows the item by
its key: of a menu item it reads the key, whether it is enabled and what is under it,
never its title. In an app without such an item, or with the item switched off, it reads
whether the app's window is minimized or in full screen, whether it can be moved and
resized, where it is and how large, and sets its place and size. The `app` log says what
was done, never in which app.

"Open at login" registers Scrollio as a login item; macOS may ask you to approve it in
System Settings under Login Items.

Key presses pass through Scrollio only:

- while a key is bound to an action, in Buttons or among an app's own buttons under Apps
  (then in every app, not only in that one), and until a key that started an action is up;
- while a button you hold stands for a modifier;
- while a Shortcut Ring is open (Esc closes it);
- while Auto Scroll is on (Esc ends it);
- while you record a key in Settings.

Otherwise it only listens to them, for the keys under Scrolling › While you hold a key,
and cannot delay them.

A script a button runs is started as a program of its own: it has none of Scrollio's
permissions (not its Accessibility access), and macOS asks for the script's own when it
needs one. On a macOS without the function for this, it runs as Scrollio's child with
Scrollio's permissions, and the `app` log says so. "Run Shortcut" starts the Shortcuts
app's tool (`/usr/bin/shortcuts run`) the same way. More in [SECURITY.md](../SECURITY.md).

## Privacy

- The only network requests Scrollio makes are the updater's, and only in a released
  copy: it asks GitHub for the file `appcast.xml` of the newest release (once a day
  while "Check for updates automatically" is on, and when you choose "Check for
  Updates…" or "Check Now"), and it downloads the disk image from GitHub when an update
  is installed. Such a request shows GitHub what every web request shows, your IP
  address, and carries two things more: the app and its version
  (`Scrollio/1.0.1 Sparkle/2.10.1`) and the languages you prefer, which macOS adds to a
  web request. Nothing about your Mac or your settings is added: Sparkle's system
  profile is off and empty. With the switch off and no check asked for, a released copy
  makes no request either; a copy built from source never makes one.
- There is no analytics and no crash reporter. The "Open" button next to "Scrollio on
  GitHub" (General) hands the page to your web browser.
- Nothing else leaves your Mac. The settings are kept in Scrollio's preferences (the
  updater's own among them: your two choices and the time of the last check), and its
  log goes to the macOS system log on the Mac (see [Diagnostics](troubleshooting.md#diagnostics)).
- A [settings file](features.md#settings-file) is written only where you save it, and the settings
  from before an import only into Scrollio's folder in Application Support; neither is
  sent anywhere. Such a file holds the paths and the identifiers of the apps on your list
  and the paths of the apps,
  files and scripts your buttons and the Shortcut Ring's places open (a path usually
  contains your account name), the web addresses they open and the names of the
  shortcuts they run, and the names you gave key combinations: look at a file before you
  pass it on.
- "Open Web Address…" fetches nothing itself: a press hands the address to the app macOS
  has for it (your web browser for a web page), and that app does what it does with it.
  A row and the ring show an address with a symbol, never the website's icon.
- Scrollio keeps no record of what you type. When key presses pass through it at all is
  under [Permissions](#permissions); what it logs is under [Diagnostics](troubleshooting.md#diagnostics).
- Besides its own settings, Scrollio reads:
  - the names of your shortcuts of the Shortcuts app, each time the submenu of "Run
    Shortcut" opens (from the Shortcuts app's tool, `shortcuts list`): to list them.
    They are kept only while Scrollio runs, and only the shortcut you choose is stored,
    by its name;
  - the macOS keyboard shortcuts for Spaces (to run them), the keyboard layout in use
    (to press the right key for shortcuts such as ⌘A, and to name keys) and the macOS
    setting for natural scrolling: for "Follow the hand"; for the wheel's first
    direction, on a new installation and when an app under Apps gets scrolling settings
    of its own; and in Settings, for Reset to Defaults in Scrolling and for the Scrolling
    preview, each time Scrolling is shown;
  - for a swipe of the desktops ("Follow the hand", and the thumb wheel's "Follow the
    wheel"): the window server's list of the desktops (Spaces) of the display under the
    pointer, for how many there are, when a swipe begins; "Follow the wheel" also hears
    from macOS that the desktop in use changed, to begin the next swipe;
  - for "Up and Down follow the hand too": four switches in the Dock's settings
    (`showMissionControlGestureEnabled`, `showDesktopGestureEnabled`,
    `showLaunchpadGestureEnabled` and `showAppExposeGestureEnabled` of `com.apple.dock`),
    which say whether the trackpad gestures for Mission Control, Show Desktop, Launchpad
    and App Exposé are on (System Settings › Trackpad › More Gestures; from macOS 26 on
    Apps has no switch of its own there, and Show Desktop's counts for both). They are read
    whether or not that switch is on: when Scrollio starts, when it becomes the active
    app, when System Settings was in front and when the Dock starts (macOS tells when
    an app starts; only the Dock's start is acted on). Where a gesture is off the Dock
    ignores the motion, so that direction runs its action once instead; where the one
    for App Exposé is on, a Mission Control that Scrollio only remembers (see below) is
    not put away with your hand. Nothing else of the Dock's settings is read, and none
    is changed. From the first hold with that switch on, Scrollio also listens to four
    accessibility notifications of the Dock and of the window manager, which say that
    Mission Control, an app's windows (App Exposé) or the desktop is shown, or that such
    a view was left, and it notices that the main mouse button was pressed outside
    Scrollio (only that it was, not where or on what: a click is how Mission Control and
    Apps are left): so the opposite move closes a view instead of opening another on
    top, and does nothing odd after a view was left. The four names carry no window, no
    title and no app, they come through the Accessibility access Scrollio already has,
    and without the switch none of this listening starts. Nothing is said about Apps:
    there, and where the notifications do not come, Scrollio remembers, for a minute and
    only while it runs, that one of its own gestures or actions opened the view, and
    hears from macOS that another app came to the front (of which it only looks whether
    it is Finder; the log counts it as "app 2", never by name), that the desktop in use
    changed, that the screens changed (it then looks at the screens' places and sizes)
    or that the displays went to sleep, to forget that view or to take a swipe back;
  - which app is under the pointer or in front, for the per-app settings and "Smooth
    Scrolling in …". With "Trackpad-style scrolling (Experimental)" on, for a wheel scroll in an
    app that gets the one-touch form, it reads the kind of the element under the pointer
    and the position of that view's scroll bar (see [Permissions](#permissions) for
    which apps and when); the scroll log gets the kinds met ("AXRow", "AXScrollArea": a
    dozen at most, each cut to 40 characters) and the bar's position, nothing else.
    With "Trackpad-style scrolling (Experimental)" on it also looks once into the
    bundle of each app that comes to the front or that you scroll in, to see whether the
    app is built on Chromium or on Firefox's engine (the names in `Contents/Frameworks`,
    and whether `Contents/MacOS` holds a browser's app loader or Firefox's engine), and
    for an app built on Chromium whether its `Info.plist` names an application class
    (`NSPrincipalClass`; nothing else of that file is used for this); for this only
    apps in the Applications folders and in /System are looked into;
  - the bundle identifier in the `Info.plist` of an app whose page you open under Apps,
    wherever the app is, to find its suggested Shortcut Ring (in Settings only, never
    while you use the mouse);
  - for the four halves of Move & Resize, the keys of the menu items of the app in front,
    or the place and size of its window (see [Permissions](#permissions));
  - the running apps, with their names and icons, to offer them in the Apps pane;
  - the place and the bundle identifier of the apps that run when Scrollio starts, and of
    each app that starts or comes to the front, to find its settings under Apps after an
    update moved it. For an app you choose in Finder, and for one on your list whose
    identifier is not known yet, it is read from the app itself (at the start and after an
    import only in the Applications folders, /System and your Library's Application
    Support, never through a link). Only the identifiers of apps on your list are kept, with their settings.
    When nothing is left where such an app was, Scrollio asks macOS where the app with
    that identifier is, for its name and icon in the settings and in the Shortcut Ring;
  - whether Logi Options+, Logitech Options or Logitech G HUB runs, while Scrollio runs
    (not while it is paused): the bundle identifiers of the running apps,
    and the names of your own processes (only the name and the owner of each), for their
    background agents. Read when Scrollio starts or wakes and ten seconds later, when an
    app starts or quits, when one of those agents ends, when Scrollio becomes the active
    app or Mouse or Buttons opens, when a Logitech device connects or disconnects and
    when a button is found taken over. Of what is read only those apps' processes are
    kept; the `logi` log names the apps and their identifiers, nothing else;
  - the macOS pointer settings, which it shows, and changes only as described under
    [Logitech MX mice](features.md#logitech-mx-mice);
  - while it runs, macOS's list of the connected input devices (without opening any),
    for [Mouse › Mice](features.md#mice): of each mouse its maker's and model's numbers,
    its serial number, its name and how it is connected, and from which source its
    events come. Of the mice you leave to macOS it keeps the numbers, the serial number
    and the name in its preferences on this Mac; its log names a mouse only by the two
    numbers ("046D:B034").

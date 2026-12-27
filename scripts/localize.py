#!/usr/bin/env python3
"""Translations of Scrollio: out of the two string catalogs, checked, and back into them.

    scripts/localize.py export <folder> [language ...]   one file per language, to be filled;
                                                         what a file there already has is kept
    scripts/localize.py areas  <file>                    the areas of a file, and what is left
    scripts/localize.py show   <file> <area> [--todo]    an area, short, to read and work from
    scripts/localize.py fill   <file> <json file or ->   put {"key": "translation", ...} into it
    scripts/localize.py check  <file ...>                what is missing or wrong in it
    scripts/localize.py merge  <file ...>                check, then write both catalogs
    scripts/localize.py status                           what the catalogs have, per language
    scripts/localize.py pseudo <language> <file>         a made-up language: English, 40 % longer
    scripts/localize.py fit    <folder> [English folder] texts that do not fit, of the render tests'
                                                         pictures (without those cut in English too)

docs/translating.md says how to translate; AGENTS.md, "Strings", has the rules of the
catalogs. A string with a count takes an object of plural forms instead of a text:
{"one": "...", "other": "..."}. Python 3, standard library only.
"""

import collections
import json
import pathlib
import re
import sys
import unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
NBSP = "\u00a0"

# name, plural forms, quotation marks (the first pair is the one to use), how an ellipsis
# at the end of a command is written. As macOS writes them (its own tables, macOS 27).
Language = collections.namedtuple("Language", "name forms quotes ellipsis")
LANGUAGES = {
    "de": Language("German", ("one", "other"), "„“‚‘", NBSP + "…"),
    "fr": Language("French", ("one", "other"), "«»“”", "…"),
    "es": Language("Spanish", ("one", "other"), "“”‘’", "…"),
    "it": Language("Italian", ("one", "other"), "“”‘’", "…"),
    "pt-BR": Language("Portuguese (Brazil)", ("one", "other"), "“”‘’", "…"),
    "nl": Language("Dutch", ("one", "other"), "‘’“”", "…"),
    "pl": Language("Polish", ("one", "few", "many", "other"), "„”«»", "…"),
    "ru": Language("Russian", ("one", "few", "many", "other"), "«»„“", "…"),
    "tr": Language("Turkish", ("one", "other"), "“”‘’", "…"),
    "ja": Language("Japanese", ("other",), "“”「」", "…"),
    "ko": Language("Korean", ("other",), "‘’“”", "…"),
    "zh-Hans": Language("Chinese, Simplified", ("other",), "“”‘’", "…"),
    "zh-Hant": Language("Chinese, Traditional", ("other",), "「」『』", "⋯"),
    "sl": Language("Slovenian", ("one", "two", "few", "other"), "»«", NBSP + "…"),
}
# Whole numbers each form is for, as an example.
EXAMPLES = {
    "pl": {"one": "1", "few": "2-4, 22-24", "many": "0, 5-21, 25", "other": "1.5 (not a whole number: write it as few)"},
    "ru": {"one": "1, 21, 31", "few": "2-4, 22-24", "many": "0, 5-20, 25", "other": "1.5 (not a whole number: write it as few)"},
    "sl": {"one": "1, 101", "two": "2, 102", "few": "3, 4, 103", "other": "0, 5-100"},
    "fr": {"one": "0, 1", "other": "2, 3, 10"},
    "pt-BR": {"one": "0, 1", "other": "2, 3, 10"},
}
PLAIN_EXAMPLES = {"one": "1", "other": "0, 2, 3, 10"}
CJK = ("ja", "ko", "zh-Hans", "zh-Hant")

# What stays as it is in every language. macOS's own names (Mission Control, Finder ...) are
# not here: some languages have a word for them, and the glossary of the language gives it.
KEPT_NAMES = [
    "Scrollio", "SmartShift", "Logi Options+", "MX Master 3S", "MX Master 4", "MX Master", "HID++", "Logitech", "GitHub",
    "Magic Mouse", "macOS", "Mos", "Caldis", "CC BY-NC 4.0", "DPI", "USB", "Bluetooth", "Esc", "mailto:", "obsidian://",
]
# ... except where macOS itself has a word for one of them: a reader knows it by that word,
# from System Settings. Counted in macOS 27.3's own tables: Bluetooth is translated in all 131
# texts in both kinds of Chinese and in no other of our languages, Magic Mouse in both texts.
MACOS_WORDS = {
    "zh-Hans": {"Bluetooth": "蓝牙", "Magic Mouse": "妙控鼠标"},
    "zh-Hant": {"Bluetooth": "藍牙", "Magic Mouse": "巧控滑鼠"},
}
KEPT_SIGNS = "⌘⌥⌃⇧›×·−+\n"
QUOTES = "\"“”„‟‘‚‛«»‹›「」『』《》〈〉"   # not ’ (an apostrophe) and not › (a path), see quotes_of


# ---------------------------------------------------------------- the catalogs

class Catalog:
    """A string catalog that is written back exactly as it was, but for what changed."""

    def __init__(self, name, path, separators, end):
        self.name, self.path, self.separators, self.end = name, ROOT / path, separators, end
        self.text = self.path.read_text(encoding="utf-8")
        self.data = json.loads(self.text)
        if self.dump() != self.text:
            sys.exit(f"{path} is not in its usual form (AGENTS.md, \"Strings\"): put that right first")

    def dump(self):
        return json.dumps(self.data, ensure_ascii=False, indent=2, separators=self.separators) + self.end

    def save(self):
        self.path.write_text(self.dump(), encoding="utf-8")

    def entries(self):
        """(key, entry) of what is translated."""
        for key, entry in self.data["strings"].items():
            if entry.get("shouldTranslate", True):
                yield key, entry


def catalogs():
    return [
        Catalog("Localizable", "Scrollio/Localizable.xcstrings", (",", ": "), "\n"),
        Catalog("Main", "Scrollio/mul.lproj/Main.xcstrings", (",", " : "), ""),
    ]


def text_of(entry, language, key=None):
    """The text of an entry in a language: a string, {form: string} or None."""
    found = entry.get("localizations", {}).get(language)
    if found is None:
        return key if language == "en" else None
    if "stringUnit" in found:
        return found["stringUnit"]["value"]
    return {form: unit["stringUnit"]["value"] for form, unit in found["variations"]["plural"].items()}


def unit_of(text):
    def unit(value):
        return {"stringUnit": {"state": "translated", "value": value}}
    if isinstance(text, dict):
        return {"variations": {"plural": {form: unit(text[form]) for form in sorted(text)}}}
    return unit(text)


def forms(text):
    """[(form or "", text)] of a string or of plural forms."""
    return list(text.items()) if isinstance(text, dict) else [("", text)]


def main_text(text):
    return text["other"] if isinstance(text, dict) else text


# ---------------------------------------------------------------- areas, and where a text is seen

AREAS = [
    ("names", "Names first: the places of Settings, the features and what Scrollio alone has. Sentences use them, so settle these before anything else."),
    ("actions", "Action menus and rows: what a button, a key, a gesture or a place of the Shortcut Ring can do; category… are the headers of the menu. Where macOS has the command, its word."),
    ("menus", "The main menu, the menu of the menu bar icon and its tooltips. Commands: Title Case in English."),
    ("general", "Settings › General: pause, updates, permissions, the About panel."),
    ("import", "Settings › General › Settings file: Export…, Import…, Restore…, and the sheet that says what a file holds before it is imported."),
    ("options-plus", "Bringing settings over from Logi Options+ (Logitech's app): the row in General, its sheet, and the step of the Welcome Guide."),
    ("scrolling", "Settings › Scrolling, with the thumb wheel."),
    ("buttons", "Settings › Buttons: the card of the mouse, the list of buttons and their actions, notes under a row."),
    ("open", "The popovers behind Open App or File…, Open Web Address… and Run Shortcut."),
    ("recorder", "The popover that records a button or a key and gives it a name and an icon; key caps."),
    ("icons", "Names of the symbols in the icon chooser: read by VoiceOver, shown as tool tips and searched. Plain names of what the picture shows."),
    ("gestures", "Settings › Gestures."),
    ("ring", "Settings › Shortcut Ring."),
    ("mouse", "Settings › Mouse: the mouse's card, macOS's own pointer settings, the settings of a Logitech MX mouse, Mice."),
    ("apps", "Settings › Apps: the list of apps, and an app's page with its own scrolling, buttons, gestures and ring."),
    ("welcome", "The Welcome Guide: up to five steps on the first start."),
    ("toasts", "Short messages that show for a few seconds on the screen, and the alert at a start from the disk image."),
    ("window", "Titles from the storyboard."),
]

NAMES = """general-tab-title scrolling-tab-title buttons-tab-title gestures-tab-title ring-tab-title
mouse-tab-title apps-tab-title shortcutRing mouseGestureNavigation scrollDrag scrollAuto pointerPrecise
thumb-wheel-title buttons-trigger-thumb-panel buttons-trigger-gesture about-tagline
scrolling-smooth scrolling-feel-label scrolling-feel-direct scrolling-feel-quick scrolling-feel-smooth
scrolling-feel-glide scrolling-feel-float scrolling-speed-label scrolling-glide-time-label scrolling-step-label
scrolling-trackpad-events scrolling-keys-header scrolling-key-faster scrolling-key-slower scrolling-key-sideways
scrolling-key-pause scrolling-key-zoom gesture-mode-interactive gesture-mode-discrete gesture-invert-horizontal
scrolling-thumb-wheel-follow mouse-wheel-managed mouse-wheel-mode-label mouse-wheel-mode-ratchet
mouse-wheel-mode-free-spin mouse-haptics mouse-wheel-force-label mouse-press-force mouse-mice-header
mouse-mice-use-scrollio mouse-mice-left-to-macos apps-detail-scrolling-same apps-detail-scrolling-own
apps-detail-scrolling-macos buttons-default gesture-action-none buttons-press-click buttons-press-double-click
buttons-press-hold buttons-own-gestures general-settings-file general-settings-file-restore about-welcome-guide
gestures-behaviour-header gestures-directions-header general-accessibility general-accessibility-override
general-input-monitoring""".split()

PREFIXES = [   # the first that fits
    ("icons", ("key-recorder-icon-name-", "key-recorder-icon-group-")),
    ("recorder", ("key-recorder-", "key-name-", "buttons-recorder-", "gesture-recorder-", "ring-recorder-", "custom-recording", "Press ESC", "button-recording")),
    ("options-plus", ("general-options-plus", "intro-options-plus")),
    ("import", ("general-settings-",)),
    ("general", ("general-", "about-")),
    ("menus", ("main-menu-", "status-", "logitech-diagnostics")),
    ("welcome", ("intro-",)),
    ("toasts", ("toast-", "openTarget", "logi_", "logi-toast", "logi-feature", "featureNotAvailable", "launch-location")),
    ("open", ("open-target-",)),
    ("scrolling", ("scrolling-", "thumb-wheel-")),
    ("gestures", ("gesture-", "gestures-", "mouse-gesture-")),
    ("ring", ("ring-",)),
    ("mouse", ("mouse-", "logi-other")),
    ("apps", ("apps-",)),
    ("buttons", ("buttons-", "button_", "list-", "preferences-")),
]

# A source file (its name, or its folder) -> the place in the interface.
FILES = [
    ("SettingsImportSheet", "the sheet of Import… and Restore… (General › Settings file)"), ("SettingsImportFlow", "General › Settings file"),
    ("OptionsPlusChanges", "the sheet of Settings from Logi Options+"), ("OptionsPlusImport", "the sheet of Settings from Logi Options+"),
    ("GeneralView", "Settings › General"), ("ScrollingView", "Settings › Scrolling"),
    ("OpenTargetConfigPopover", "the popover of Open App or File…"), ("WebAddressPopover", "the popover of Open Web Address…"),
    ("AppleShortcuts", "the submenu Run Shortcut"), ("ButtonActionPullDown", "the action menu of a button"),
    ("ButtonPlaceMenu", "the menu Which Button Is This? (Buttons)"), ("TriggerChoice", "the button menu of Gestures and Shortcut Ring"),
    ("ButtonsView", "Settings › Buttons"), ("ButtonGesturesSheet", "the sheet Own Gestures…"), ("GesturesView", "Settings › Gestures"),
    ("RingPlaceMenu", "the menu of a place in the drawing (Shortcut Ring)"), ("RingView", "Settings › Shortcut Ring"),
    ("MouseView", "Settings › Mouse"), ("ApplicationPage", "an app's page (Settings › Apps)"), ("ApplicationView", "Settings › Apps"),
    ("IntroductionWindow", "the Welcome Guide"), ("ShortcutIcon", "the icon chooser of the recorder"),
    ("ShortcutLabel", "the recorder's popover, name and icon"), ("Keys", "the recorder's popover"),
    ("StatusItemManager", "the menu of the menu bar icon"), ("MainMenuManager", "the main menu, the About panel"),
    ("PreferencesWindow", "the Settings window"), ("ScrollSettings", "Settings › Scrolling"), ("SystemShortcut", "action menus and rows"),
    ("ShortcutRing", "the Shortcut Ring"), ("ShortcutExecutor", "a toast"), ("LogiToastText", "a toast"), ("LogiDeviceSession", "a toast"),
    ("AppRunController", "a toast"), ("LogiOtherApps", "Mouse and Buttons"), ("AppDelegate", "an alert at the start"), ("Main.storyboard", "the storyboard"),
]


def area_of(key, catalog):
    if catalog == "Main":
        return "window"
    if key in NAMES:
        return "names"
    for area, prefixes in PREFIXES:
        if key.startswith(prefixes):
            return area
    return "actions"


def call_sites():
    """key -> the places of the interface whose code names it."""
    sites = collections.defaultdict(list)
    literal = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
    for path in sorted((ROOT / "Scrollio").rglob("*.swift")):
        place = next((where for part, where in FILES if part in str(path.relative_to(ROOT))), None)
        if place is None:
            continue
        for line in path.read_text(encoding="utf-8").splitlines():
            if line.lstrip().startswith("//"):
                continue
            for found in literal.findall(line):
                if place not in sites[found]:
                    sites[found].append(place)
    return sites


def where_seen(key, sites):
    """From the call sites; a key put together in code has the one of its beginning."""
    stem = key
    for suffix in ("-override", "-detail"):
        stem = stem[: -len(suffix)] if stem.endswith(suffix) and key not in sites else stem
    return "; ".join((sites.get(key) or sites.get(stem) or [])[:3])


# ---------------------------------------------------------------- how much room a text has

# Measured in the interface at 13 pt (about 6.2 pt a character), and tried with texts 40 %
# longer than the English.
ROOM = [
    (20, """general-tab-title scrolling-tab-title buttons-tab-title gestures-tab-title ring-tab-title
        mouse-tab-title apps-tab-title"""),                                    # the sidebar
    (16, """apps-detail-part-scrolling apps-detail-part-buttons apps-detail-part-gestures
        apps-detail-part-ring"""),                       # four segments: see PARTS
    (11, """scrolling-feel-direct scrolling-feel-quick scrolling-feel-smooth scrolling-feel-glide
        scrolling-feel-float"""),                                              # five segments
    (18, "mouse-wheel-mode-ratchet mouse-wheel-mode-free-spin mouse-wheel-mode-smartshift"),
    (30, "gesture-mode-discrete gesture-mode-interactive"),
    (14, "open-target-mode-open open-target-mode-run"),
    (11, """scrolling-speed-shorter scrolling-speed-farther scrolling-glide-time-shorter
        scrolling-glide-time-longer scrolling-step-smaller scrolling-step-larger
        gesture-tracking-speed-slower gesture-tracking-speed-faster mouse-pointer-speed-slower
        mouse-pointer-speed-faster mouse-macos-tracking-speed-slow mouse-macos-tracking-speed-fast
        mouse-precise-pointer-slow mouse-precise-pointer-fast mouse-haptics-strength-light
        mouse-haptics-strength-strong mouse-press-force-light mouse-press-force-firm
        mouse-wheel-force-soft mouse-wheel-force-firm mouse-wheel-sensitivity-later
        mouse-wheel-sensitivity-sooner"""),                                    # the two ends of a slider
    (20, """buttons-trigger-left buttons-trigger-right buttons-trigger-middle buttons-trigger-back
        buttons-trigger-forward buttons-trigger-gesture buttons-trigger-mode-shift
        buttons-trigger-thumb-panel buttons-trigger-pointer-speed
        buttons-default-effect-back buttons-default-effect-forward buttons-default-effect-middle
        logiSmartShiftToggle"""),                    # the name of a row; inside "Default (…)" too
    (24, """thumb-wheel-function-scroll thumb-wheel-function-zoom thumb-wheel-function-tabs
        thumb-wheel-function-desktops thumb-wheel-function-back-forward thumb-wheel-function-volume
        apps-detail-scrolling-same apps-detail-scrolling-own apps-detail-scrolling-macos
        mouse-mice-use-scrollio mouse-mice-left-to-macos"""),                  # pop-up menus
    (28, "shortcutRing mouseGestureNavigation scrollDrag scrollAuto pointerPrecise"),   # as actions
    (17, """intro-feel-caption-direct intro-feel-caption-quick intro-feel-caption-smooth
        intro-feel-caption-glide intro-feel-caption-float"""),                 # under a feel, in its card
    (22, "intro-feature-scrolling intro-feature-buttons intro-feature-gestures"),
    (40, "intro-finish-next-buttons intro-finish-next-gestures intro-finish-next-ring"),
    (48, "key-recorder-label-note key-recorder-label-note-settings"),
    (34, "key-recorder-name-placeholder"),
    (24, "key-recorder-record-again"),
    (14, "buttons-default"),
    (20, "scrolling-key-none"),
    (18, "gesture-follow-action-value"),                                       # after an action's name
    (34, "gesture-follow-apps-value"),
]
LIMITS = {key: limit for limit, keys in ROOM for key in keys.split()}
PARTS = ["apps-detail-part-scrolling", "apps-detail-part-buttons", "apps-detail-part-gestures", "apps-detail-part-ring"]
PARTS_ROOM = 50     # of the four together: each segment is as wide as its word
ACTION_LIMIT = 28   # a row's action menu is 240 pt wide, 178 pt of them for the title


def limit_of(key, english, catalog):
    """The most characters that fit where the interface is narrow (one full-width character
    of Chinese, Japanese or Korean counts as two); None where a text may wrap or grow."""
    if key in LIMITS:
        return max(LIMITS[key], width_of(english))
    if area_of(key, catalog) == "actions" and not key.startswith("category") and not key.endswith("Desc"):
        return max(ACTION_LIMIT, width_of(english))
    return None


def width_of(text):
    text = re.sub(r"%(\d+\$)?[@d]", "", text)
    return sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in text)


# ---------------------------------------------------------------- names inside sentences

PLACES = ["general-tab-title", "scrolling-tab-title", "buttons-tab-title", "gestures-tab-title", "ring-tab-title", "mouse-tab-title", "apps-tab-title"]

# Labels of the interface that other texts name word for word: these must name them in the
# translation as the label itself is translated.
LABELS = """scrolling-smooth scrolling-trackpad-events scrolling-keys-header scrolling-key-sideways scrolling-glide-time-label scrolling-feel-label
gesture-mode-interactive gesture-invert-horizontal scrolling-thumb-wheel-follow mouse-wheel-managed general-launch-at-login
general-settings-file general-settings-file-restore apps-detail-scrolling-same apps-detail-scrolling-macos apps-limit
apps-ring-use-suggested mouse-gesture-device-tracking intro-open-settings-button intro-open-settings-button-override
general-accessibility general-accessibility-override general-input-monitoring general-show-in-menu-bar gestures-behaviour-header
open-target-action pointerPrecise mouseGestureNavigation open-target-title main-menu-check-for-updates
mouse-mice-left-to-macos""".split()


def place_pattern(name):
    """Where English names a place of Settings, and does not just use the word."""
    name = re.escape(name)
    return re.compile(
        rf"(?:\b[Uu]nder|\b[Ii]n|\b[Ff]rom|\b[Aa]s|\bto|›) (?:the )?{name}\b(?! in\b)(?!-)"
        rf"|\b{name} ›|^{name}$"
    )


# English texts that use a place's word for something else (a kind of action, macOS's Apps),
# and texts that name a place in another way than the pattern finds.
NOT_A_PLACE = {"key-recorder-label-note",   # the ring itself: a language may inflect it
               "categoryMouseScroll", "appExposeApps", "apps-list-header", "general-options-plus-mouse", "mouse-header-any-mouse"}
ALSO_NAMES = {
    "general-input-monitoring-off-line": ["general-tab-title"],
    "intro-options-plus-picture": ["gestures-tab-title", "mouse-tab-title"],
}


def names_in(key, english, sources):
    """The keys of the places and labels that this English text names."""
    text = main_text(english)
    # (A path in System Settings has macOS's own names.)
    ours = re.sub(r"System Settings › [A-Z]\w+", "System Settings", text)
    found = [place for place in PLACES
             if key != place and key not in NOT_A_PLACE and place_pattern(sources[place]).search(ours)]
    found += [place for place in ALSO_NAMES.get(key, []) if place not in found]
    for label in LABELS:
        name = plain_label(sources[label])
        if key == label or name in (text, plain_label(text)) or key == "about-tagline":
            continue
        if not re.search(rf"(?<!\w){re.escape(name)}(?!\w)", text):
            continue
        # One word is a label only in quotation marks or with its capital inside a sentence.
        if " " in name or f"“{name}" in text or re.search(rf"[^.!?›:] {re.escape(name)}(?!\w)", text):
            if name not in [plain_label(sources[other]) for other in found]:
                found.append(label)
    return found


def plain_label(text):
    """A label as a sentence names it: without (Beta) and without the ellipsis."""
    return re.sub(r"[ \u00a0]?[(（][^)）]*[)）]$", "", text).rstrip("…⋯ " + NBSP)


# ---------------------------------------------------------------- a language's file

def export(folder, codes):
    folder = pathlib.Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    both, sites = catalogs(), call_sites()
    sources = {key: main_text(text_of(entry, "en", key)) for c in both for key, entry in c.entries()}
    for code in codes or LANGUAGES:
        language = LANGUAGES[code]
        path = folder / f"{code}.json"
        before = {s["key"]: s for s in strings(json.loads(path.read_text(encoding="utf-8")))} if path.exists() else {}
        areas = collections.OrderedDict((name, []) for name, _ in AREAS)
        differ = []
        for catalog in both:
            for key, entry in catalog.entries():
                english = text_of(entry, "en", key)
                counted = isinstance(english, dict)
                item = {"key": key, "catalog": catalog.name, "english": english}
                comment = entry.get("comment", "")
                if comment and catalog.name == "Localizable":
                    item["comment"] = comment
                if catalog.name == "Localizable" and where_seen(key, sites):
                    item["where"] = where_seen(key, sites)
                if arguments(main_text(english)):
                    item["arguments"] = " ".join(f"%{n}${t}" for n, t in sorted(arguments(main_text(english)).items()))
                names = names_in(key, english, sources)
                if names:
                    item["names"] = {name: sources[name] for name in names}
                limit = limit_of(key, main_text(english), catalog.name)
                if limit:
                    item["limit"] = limit
                old = before.get(key, {})
                filled = old.get("translation") if any(text for _, text in forms(old.get("translation", ""))) else None
                translation = text_of(entry, code)
                if filled and old["english"] == english:
                    if translation and translation != filled:
                        differ.append(key)
                    translation = filled
                elif filled:
                    # The English changed. The catalog's text is as old as the file's, unless
                    # somebody has put a new one there since.
                    item["before"] = {"english": old["english"], "translation": filled}
                    translation = None if translation == filled else translation
                if counted and not isinstance(translation, dict):
                    translation = {form: "" for form in language.forms}
                item["translation"] = translation or ""
                areas[area_of(key, catalog.name)].append(item)
        areas["names"].sort(key=lambda item: NAMES.index(item["key"]))
        examples = EXAMPLES.get(code, PLAIN_EXAMPLES)
        document = {
            "language": code,
            "name": language.name,
            "plural forms": {form: examples.get(form, "every number") if len(language.forms) > 1 else "every number" for form in language.forms},
            "quotation marks": language.quotes[:2],
            "ellipsis of a command": language.ellipsis,
            "areas": [{"area": name, "about": about, "strings": areas[name]} for name, about in AREAS],
        }
        save(path, document)
        print(f"{path}: {sum(map(len, areas.values()))} strings, {len(missing(document))} to translate")
        if differ:
            print(f"    the catalog has another text than this file, the file's stays: {', '.join(differ)}")


def save(path, document):
    pathlib.Path(path).write_text(json.dumps(document, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


def load(path):
    document = json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    if document.get("language") not in LANGUAGES:
        sys.exit(f"{path}: not a file of this script")
    return document


def strings(document):
    return [item for area in document["areas"] for item in area["strings"]]


def missing(document):
    return [item for item in strings(document) if not all(text for _, text in forms(item["translation"]))]


def areas(path):
    document = load(path)
    for area in document["areas"]:
        left = sum(not all(text for _, text in forms(i["translation"])) for i in area["strings"])
        print(f"{area['area']:13} {len(area['strings']):4} strings, {left:4} to translate   {area['about']}")


def show(path, name, todo):
    document = load(path)
    area = next((a for a in document["areas"] if a["area"] == name), None)
    if area is None:
        sys.exit("areas: " + ", ".join(a["area"] for a in document["areas"]))
    print(f"# {area['about']}")
    known = {item["key"]: main_text(item["translation"]) for item in strings(document)}
    for item in area["strings"]:
        done = all(text for _, text in forms(item["translation"]))
        if todo and done:
            continue
        print(f"\n{item['key']}")
        for form, text in forms(item["english"]):
            print(f"  en{'.' + form if form else ''}: {visible(text)}")
        for form, text in forms(item["translation"]):
            if text or isinstance(item["translation"], dict):
                print(f"  {document['language']}{'.' + form if form else ''}: {visible(text)}")
        elsewhere = [place for place in item.get("where", "").split("; ") if place and not area["about"].lower().startswith(place.lower())]
        notes = [item.get("comment"), elsewhere and "seen in " + ", ".join(elsewhere), item.get("limit") and f"at most {item['limit']} characters"]
        if item.get("names"):
            notes.append("names " + ", ".join(f"“{en}” ({known[key] or key})" for key, en in item["names"].items()))
        if item.get("before"):
            notes.append("the English changed; before: " + json.dumps(item["before"], ensure_ascii=False))
        for note in filter(None, notes):
            print(f"  - {note}")


def visible(text):
    return text.replace("\n", "\\n")


def normalized(text, code):
    """The spaces a keyboard does not show: no-break spaces where the language has them."""
    if code == "fr":
        text = re.sub(r"[ \u202f](?=[:;!?»])", NBSP, text)
        text = re.sub(r"«[ \u202f]?(?=\S)", "«" + NBSP, text)
        text = re.sub(r"(?<=[^\s«])»", NBSP + "»", text)
        text = text.replace("'", "’")
    if code in ("de", "sl"):
        text = re.sub(r"(?<=\w)[ \u202f]?…", NBSP + "…", text)
    return text


def fill(path, source):
    """Puts translations into a file. "=" for a string whose English changed: what was there
    before is still right."""
    document = load(path)
    new = json.loads(sys.stdin.read() if source == "-" else pathlib.Path(source).read_text(encoding="utf-8"))
    by_key = {item["key"]: item for item in strings(document)}
    unknown = [key for key in new if key not in by_key]
    if unknown:
        sys.exit("no such key, nothing was written: " + ", ".join(unknown))
    code = document["language"]
    for key, text in new.items():
        item = by_key[key]
        if text == "=" and item.get("before"):
            text = item["before"]["translation"]
        if isinstance(item["english"], dict) != isinstance(text, dict):
            sys.exit(f"{key}: {'needs the plural forms ' + ', '.join(LANGUAGES[code].forms) if isinstance(item['english'], dict) else 'takes one text'}; nothing was written")
        item["translation"] = {form: normalized(t, code) for form, t in text.items()} if isinstance(text, dict) else normalized(text, code)
        item.pop("before", None)
    save(path, document)
    print(f"{len(new)} filled, {len(missing(document))} left")


# ---------------------------------------------------------------- the check

SPECIFIER = re.compile(r"%(?:(\d+)\$)?(@|(?:ll|l)?d|%)")


def arguments(text):
    """{position: type} of what a format reads."""
    found, following = {}, 1
    for match in SPECIFIER.finditer(text):
        if match.group(2) == "%":
            continue
        if match.group(1):
            position = int(match.group(1))
        else:
            position, following = following, following + 1
        found[position] = "@" if match.group(2) == "@" else "d"
    return found


def quotes_of(text):
    """The quotation marks in a text: not the arrow of a path (it stands between spaces) and
    not an apostrophe inside a word."""
    found = []
    for i, c in enumerate(text):
        around = text[i - 1:i] + text[i + 1:i + 2]
        if c == "›" and (text[i - 1:i] in (" ", NBSP) or text[i + 1:i + 2] in (" ", NBSP)):
            continue
        if c in "’'" and text[i - 1:i].isalnum() and (text[i + 1:i + 2].isalnum() or text[i + 1:i + 2] in "%"):
            continue
        if c in QUOTES or c in "’'" and not around.isalnum():
            found.append(c)
    return found


def problems(document):
    """(errors, warnings) of a file: [(key, what)]."""
    code = document["language"]
    language = LANGUAGES[code]
    errors, warnings = [], []
    translated = {item["key"]: main_text(item["translation"]) for item in strings(document)}
    for item in strings(document):
        key, english, text = item["key"], item["english"], item["translation"]
        if isinstance(english, dict):
            if not isinstance(text, dict) or set(text) != set(language.forms):
                errors.append((key, "needs the plural forms " + ", ".join(language.forms)))
                continue
        elif isinstance(text, dict):
            errors.append((key, "takes one text, not plural forms"))
            continue
        for form, value in forms(text):
            source = english.get(form, english["other"]) if isinstance(english, dict) else english
            label = f"{key} ({form})" if form else key
            def error(what):
                errors.append((label, f"{what}: {visible(value)!r}"))
            def warn(what):
                warnings.append((label, f"{what}: {visible(value)!r}"))
            if not value.strip():
                errors.append((label, "not translated"))
                continue
            if value == key and source != key:
                error("shows the key")
            if arguments(value) != arguments(source):
                error(f"other arguments than {visible(source)!r}")
            if arguments(source) and re.search(r"%(?!(?:\d+\$)?(?:@|d|%))", value):
                error("a lone % in a text with arguments (write %%)")
            if len(arguments(source)) > 1 and 0 < len(re.findall(r"%\d+\$", value)) < len(arguments(source)):
                error("number every argument or none (%1$@)")
            for side, strip in (("start", str.lstrip), ("end", str.rstrip)):
                a, b = len(source) - len(strip(source)), len(value) - len(strip(value))
                if a != b:
                    error(f"another space at the {side} than in English")
            for sign in KEPT_SIGNS:
                a, b = (text.replace("Logi Options+", "").count(sign) for text in (source, value))
                if a != b:
                    (error if sign in "⌘⌥⌃⇧›\n" else warn)(f"{visible(sign)} {b} times, in English {a}")
            for name in KEPT_NAMES:
                if not re.search(rf"(?<!\w){re.escape(name)}(?!\w)", source):
                    continue
                word = MACOS_WORDS.get(code, {}).get(name)
                if word and word in value:
                    continue
                # (macOS writes some of these names with a no-break space.)
                if name not in value.replace(NBSP, " "):
                    error(f"“{name}” is missing" + (f" (in macOS: {word})" if word else ""))
                elif word:
                    warn(f"macOS calls “{name}” “{word}” in this language")
            used = quotes_of(value)
            wrong = sorted({c for c in used if c not in language.quotes and not (code == "nl" and c == "'")})
            if wrong:
                error(f"quotation marks {' '.join(wrong)}, not {language.quotes[0]}…{language.quotes[1]}")
            if quotes_of(source) and not used:
                error(f"the quotation marks are missing ({language.quotes[0]}…{language.quotes[1]})")
            if "..." in value:
                error("three full stops, not an ellipsis")
            if source.endswith("…") and not value.endswith(language.ellipsis):
                error(f"ends like a command: {language.ellipsis!r}")
            if not source.endswith("…") and value.endswith(("…", "⋯")):
                error("an ellipsis at the end that English does not have")
            if normalized(value, code) != value:
                error("the no-break spaces of the language (fill puts them in)")
            if source[-1:] == "." and value[-1:] not in ".。" or source[-1:] != "." and value[-1:] in ".。" and value[-1:]:
                warn(f"full stop at the end: in English {'one' if source[-1:] == '.' else 'none'}")
            if value == source and len(source) > 3 and re.search("[a-z]{3}", re.sub("|".join(map(re.escape, KEPT_NAMES)), "", source)) and key not in SAME:
                warn("the same as in English")
            limit = limit_of(key, main_text(english), item["catalog"])
            if limit and width_of(value) > limit and key not in PARTS:
                warn(f"{width_of(value)} characters, room for {limit}")
            if key == "general-settings-file-default-name" and re.search("[/:]", value):
                error("a file's name cannot hold / or :")
            for name in item.get("names", {}):
                wanted = plain_label(translated.get(name) or "")
                if wanted and unquoted(wanted) not in unquoted(value):
                    (error if name in PLACES else warn)(f"“{item['names'][name]}” is called “{translated[name]}” ({name})")
    together = sum(width_of(translated.get(key) or "") for key in PARTS)
    if together > PARTS_ROOM:
        warnings.append((PARTS[0] + " and the three after it", f"{together} characters together, room for {PARTS_ROOM}: they stand side by side"))
    return errors, warnings


def unquoted(text):
    """For a comparison of names: no quotation marks (a name in another takes the inner
    ones), no difference between capitals and small letters."""
    return "".join(c for c in text if c not in QUOTES + "’'").lower()


# Names that many languages do not translate: no warning when they are as in English.
SAME = set("""spotlight missionControl appExpose categoryFinderActions modifierOption modifierShift
modifierControl modifierCommand escapeKey key-name-home key-name-end key-name-page-up key-name-page-down
key-name-caps-lock general-options-plus-left-out-smart-action general-options-plus-name-app-expose
about-version about-version-commit about-version-commit-date apps-tab-title apps-list-header appExposeApps
bga-wG-iim.title""".split())


def check(paths):
    bad = False
    for path in paths:
        document = load(path)
        errors, warnings = problems(document)
        for kind, found in (("error", errors), ("warning", warnings)):
            for key, what in found:
                print(f"{document['language']} {kind}: {key}: {what}")
        print(f"{document['language']}: {len(strings(document))} strings, {len(missing(document))} missing, {len(errors)} errors, {len(warnings)} warnings")
        bad = bad or bool(errors)
    return bad


def merge(paths):
    if check(paths):
        sys.exit("nothing was merged: put the errors right first")
    both = catalogs()
    entries = {(c.name, key): entry for c in both for key, entry in c.entries()}
    for path in paths:
        document = load(path)
        code = document["language"]
        gone, changed = [], []
        for item in strings(document):
            entry = entries.get((item["catalog"], item["key"]))
            if entry is None:
                gone.append(item["key"])
                continue
            if text_of(entry, "en", item["key"]) != item["english"]:
                changed.append(item["key"])
                continue
            localizations = entry.setdefault("localizations", {})
            localizations[code] = unit_of(item["translation"])
            entry["localizations"] = {name: localizations[name] for name in sorted(localizations)}
        done = {(item["catalog"], item["key"]) for item in strings(document)}
        new = [key for (catalog, key), entry in entries.items() if (catalog, key) not in done]
        for what, keys in (("no longer in the catalogs, left out", gone),
                           ("in English different since the export, not merged", changed),
                           ("new since the export", new)):
            if keys:
                print(f"{code}: {what}: {', '.join(keys)}")
        if changed or new:
            print(f"{code}: export into the same folder again, and translate what `show --todo` lists")
    for catalog in both:
        catalog.save()
    print("merged; now: git diff --stat, and the tests of PreferencesLocalizationTests")


def status():
    both = catalogs()
    for code, language in LANGUAGES.items():
        have = [text_of(entry, code) is not None for c in both for _, entry in c.entries()]
        print(f"{code:8} {language.name:22} {sum(have):5} of {len(have)}")


def pseudo(code, path):
    """English made 40 % longer, word by word, to see what does not fit before a real
    language comes. Never merged into what is committed."""
    document = load(path)
    language = LANGUAGES[code]
    keep = re.compile(r"(%(?:\d+\$)?[@d]|" + "|".join(map(re.escape, KEPT_NAMES)) + r"|[⌘⌥⌃⇧›×·−+\n…\"“”]|\S+://\S*|\S+@\S+)")

    def longer(text):
        # Each word by its own length, so that a name is as long in a sentence as alone.
        def grow(match):
            word = match.group(0)
            more, middle = max(1, round(0.4 * len(word))), len(word) // 2 + 1
            return word[:middle] + ("ueaio" * more)[:more] + word[middle:]
        parts = keep.split(text)
        out = "".join(p if i % 2 else re.sub(r"[^\W\d_]{2,}", grow, p) for i, p in enumerate(parts))
        opening = True
        result = ""
        for c in out:
            if c in "\"“”":
                c = language.quotes[0 if c == "“" or c == "\"" and opening else 1]
                opening = not opening
            result += c
        if result.endswith("…"):
            result = result[:-1] + language.ellipsis
        return normalized(result, code)

    for item in strings(document):
        if isinstance(item["english"], dict):
            item["translation"] = {form: longer(item["english"].get(form, item["english"]["other"])) for form in language.forms}
        else:
            item["translation"] = longer(item["english"])
    save(path, document)
    print(f"{path}: English, 40 % longer")


def fit(folder, english=None):
    """What `TextFit` found beside the pictures of the render tests, each text once."""
    def rows(path):
        file = pathlib.Path(path) / "text-fit.tsv"
        if not file.exists():
            sys.exit(f"{file} is missing: the render tests write it beside their pictures")
        first, *lines = [line.split("\t") for line in file.read_text(encoding="utf-8").splitlines()]
        print(f"{path}: drawn in {first[1]}")
        return lines
    known = {(row[0], row[1], row[2]) for row in rows(english)} if english else set()
    found = collections.OrderedDict()
    for picture, kind, path, needs, has, text in rows(folder):
        if (picture, kind, path) not in known:
            found.setdefault((kind, text), []).append((picture, needs, has))
    names = {"cut": "cut off", "lines": "too many lines", "over": "over other text", "outside": "past the edge"}
    for (kind, text), places in sorted(found.items()):
        picture, needs, has = places[0]
        print(f"{names[kind]:15} needs {needs}, has {has}: {text}\n{'':15} {picture}.png" + (f" and {len(places) - 1} more" if len(places) > 1 else ""))
    print(f"{len(found)} texts")


def main(arguments):
    command, rest = (arguments[0], arguments[1:]) if arguments else ("", [])
    if command == "export" and rest:
        export(rest[0], rest[1:])
    elif command == "areas" and len(rest) == 1:
        areas(rest[0])
    elif command == "show" and len(rest) >= 2:
        show(rest[0], rest[1], "--todo" in rest)
    elif command == "fill" and len(rest) == 2:
        fill(*rest)
    elif command == "check" and rest:
        sys.exit(1 if check(rest) else 0)
    elif command == "merge" and rest:
        merge(rest)
    elif command == "status":
        status()
    elif command == "pseudo" and len(rest) == 2:
        pseudo(*rest)
    elif command == "fit" and 1 <= len(rest) <= 2:
        fit(*rest)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])

# Translating Scrollio

Scrollio is written in English and translated into German, French, Spanish, Italian,
Portuguese (Brazil), Dutch, Polish, Russian, Turkish, Japanese, Korean, Chinese (Simplified
and Traditional) and Slovenian. macOS picks the language; System Settings › General ›
Language & Region › Applications sets another one for Scrollio alone. A string a language
does not have is shown in English.

A word that reads wrong in your language is a bug: say which one and what it should be in an
issue, or change it in `Scrollio/Localizable.xcstrings` (search for the wrong text).

## How to work

```bash
scripts/localize.py export <folder> de        # <folder>/de.json: every string, with what it needs
scripts/localize.py areas <folder>/de.json    # the areas, and how much is left in each
scripts/localize.py show <folder>/de.json names          # one area, to read
scripts/localize.py fill <folder>/de.json names.json     # {"scrolling-feel-glide": "…", …} into the file
scripts/localize.py check <folder>/de.json    # what is missing or wrong
scripts/localize.py merge <folder>/de.json    # into both catalogs, once the check has no error
```

1. Do the area `names` first, all of it: the places of Settings, the features, the words
   only Scrollio has. Every other text uses them.
2. Then one area after the other, in the order of `areas`: they are grouped as they are seen.
3. `show` says for each string where it is seen, what `%@` stands for, how much room there is
   and which names it uses. A string with a number takes an object of plural forms:
   `{"one": "%d App auf der Liste", "other": "%d Apps auf der Liste"}`.
4. An error of `check` must go. A warning is a question: look, and leave it when it is right.
5. Read the whole once more at the end, area by area, as somebody who never saw the English.

### When English changes later

Keep the folder with the files: they know the English each translation was made from; the
catalogs do not. After new or changed strings, from the merged sources:

```bash
scripts/localize.py export <folder>                    # keeps what is filled in, empties only what is new or changed
scripts/localize.py areas <folder>/de.json             # which areas have something to do
scripts/localize.py show <folder>/de.json apps --todo  # only that, a changed one with its text from before
scripts/localize.py fill <folder>/de.json new.json     # "=" for a key: the text from before is still right
scripts/localize.py check <folder>/de.json && scripts/localize.py merge <folder>/de.json
```

A merge puts the file's texts over the catalog's: a text corrected by hand in the catalog
goes into the file too (`export` names the strings where the two differ). A file merged
without a new export puts in what still fits, and lists what is new, changed or gone.

## The voice

Scrollio speaks as macOS does: calm, short, plain. It says what a thing does for the reader,
not how it works.

- Translate what is meant, not the words. "Glides a little after you stop, like a trackpad."
  may become any sentence a person would say in your language.
- Short sentences, one thought each. No exclamation marks, no praise ("powerful", "easy"), no
  jargon ("HID", "event"), no "please".
- A switch or a row is named by what it is; the small line under it says what happens.
- Something that does not work says so in one sentence and gives the way out in the next.
- Numbers, "Esc", "DPI", "USB" stay. A dash or a semicolon where English has a full stop is
  rarely better.

## The rules

**Address.** Speak to the reader as macOS does in your language: German "du", French
"vous", Spanish and Italian "tú" and "tu", Dutch "je", Portuguese "você", Polish "Ty" (Twój),
Russian "Вы" (Ваш, with a capital), Turkish "siz", Chinese 你, Japanese です・ます, Korean
-ㅂ니다 and -십시오. Slovenian is formal: vikanje ("Pridržite gumb", "vaš Mac"). The glossary of
your language has sentences of macOS's own: do as they do. Commands in menus and on buttons
have the form macOS gives them (infinitive, imperative or noun).

**macOS's words.** What macOS has a word for is called by that word: Accessibility, Input
Monitoring, Mission Control, trackpad, pointer, scroll, desktop, Undo, Show in Finder. A
reader looks for it in System Settings.

**Names of places.** The sidebar has General, Scrolling, Buttons, Gestures, Shortcut Ring,
Mouse and Apps. Sentences send people there ("Set the directions under Gestures.", "Show in
Buttons", "Scrolling › While you hold a key"). A place is written exactly as in the sidebar,
never inflected and never replaced by another word. Where the grammar wants an ending, put a
word before the name ("v razdelku Kretnje", "w sekcji Gesty") or the name in quotation marks
(„Gesten“), as macOS does in your language. The same goes for the name of a switch or a
button inside a sentence ("while Smooth scrolling is off"): the check tells you which.

- English does not say "pane", "part", "tab" or "page" for these places, nor "everywhere";
  a helper word is fine where your language needs one, but use one word for it throughout.
- An app's place is written with an arrow: "Safari › Buttons". The arrow stays, with its
  spaces.
- "Default" is what a button does without Scrollio; "No Action" is an empty direction or
  place. Two different words.
- "Left to macOS" and "the way macOS does" say that Scrollio keeps out of it.
- "Same as Scrolling", "Use settings from Gestures": the app follows that place.

**What stays.** Scrollio, SmartShift, Logi Options+, Logitech, MX Master, HID++, Bluetooth,
Magic Mouse, macOS, GitHub; the modifier keys ⌘ ⌥ ⌃ ⇧; line breaks; × · − +. The exception is
a name that macOS itself translates, as in Chinese: 蓝牙 / 藍牙 for Bluetooth, 妙控鼠标 / 巧控滑鼠
for Magic Mouse. Then macOS's word is right, because the reader knows the thing by it from
System Settings (`MACOS_WORDS` in the script is the list). Scrollio is not inflected: put
a word before it ("aplikacija Scrollio") if you must.

**Arguments.** `%@` is a text that comes in, `%d` a number; `show` says what. Keep each one.
In another order they are numbered: `%2$@ … %1$@`. What comes in is always in its basic form,
and starts with a capital if it is a button or an app: word the sentence so that this is right
("Default button: %@" rather than a case your language would inflect). Where a list comes in
("Back button and Middle button"), the sentence must be right for two and for many.

**Plural forms.** Each form holds `%d` too, also "one": in Russian it is used for 21 as well,
in Slovenian for 101. Polish and Russian: write "other" as "few".

**Marks.** The quotation marks and the ellipsis of your language, as macOS writes them
(`fill` puts in the no-break spaces of French, German and Slovenian). A text that ends in "…"
in English opens something that asks for more: keep it. A line without a full stop gets none.

**Room.** A text with a limit stands in a narrow place: a button, a segment, a pop-up menu, a
value beside a slider. Stay under it (a character of Chinese, Japanese or Korean counts as
two). Everything else may wrap; still, a text half as long again as the English is usually a
text that says too much.

**Lower case.** `apps-summary-…` and `logi-feature-…` stand inside a sentence or a list:
write them as such.

**Search.** The names of the icons (`icons`) are also what the search of the icon chooser
finds: use the word a person would type.

## Looking at it

`docs/development.md`, "Other languages", says how to draw every pane, sheet and step in a
language and how to list the texts that do not fit.

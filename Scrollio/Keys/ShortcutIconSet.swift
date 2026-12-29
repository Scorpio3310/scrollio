//
//  ShortcutIconSet.swift
//  Scrollio
//
//  The icons a recorded key combination can be given (`ShortcutLabel.Icon`): a chosen set
//  of SF Symbols in a few groups, for the choice in the recorder's popover, and how an
//  icon is drawn small (a row's pull-down, the popover's own button).
//
//  The set is a choice, not a catalogue: what a keyboard shortcut of an app usually does
//  (go back, reload, copy, save, zoom, crop, align, play, send, build, hide …). Every name
//  in it is an SF Symbol that macOS 14 has (a test asks the Mac it runs on for each; that
//  Mac runs a newer macOS, so 14 itself is not asked).
//  The search also finds the other SF Symbols by the words of their names
//  (`more(matching:)`), and every symbol by the name of the action of Scrollio's own list
//  that shows it, in the language of the app ("Kopieren"): the extra words here are English.
//  `SymbolNames.txt` is a plain list of names, about 2,200, one to a
//  line. macOS draws them; nothing of Apple's is in the app. The list holds what macOS 14.0
//  has and leaves out every symbol Apple restricts to its own products and features, under
//  the name it has now or the newest one (`ShortcutIconChooserTests` asks this Mac's own
//  lists), the filled and enclosed variants, older names of a symbol that has a newer one,
//  other scripts, and signs that only name a letter, a number or a key of a game controller.
//  Anything else is the one character the user types instead, or a picture of the user's
//  own. A stored symbol does not have to be in the set: a file may name another, and it is
//  shown if this Mac has it.
//

import Cocoa

enum ShortcutIconSet {

    struct Symbol: Equatable {
        /// The SF Symbol's name, which is also what is stored.
        let name: String
        /// More words the search finds it by, beside the words of its name.
        let words: String

        /// What VoiceOver reads and the tool tip shows: "Reload arrow"
        /// (`ShortcutIconSet.readableName(ofSymbol:)`).
        var readableName: String {
            return ShortcutIconSet.readableName(ofSymbol: name)
        }

        /// What the search looks at, made once with the symbol: the words of its name, of its
        /// readable name, of its extra words and of the listed actions that show it, without
        /// capitals and accents.
        private let searched: [String]

        init(name: String, words: String) {
            self.name = name
            self.words = words
            searched = Self.words(of: [
                name, ShortcutIconSet.readableName(ofSymbol: name), words, ShortcutIconSet.actionNames[name] ?? "",
            ].joined(separator: " "))
        }

        /// Whether every word of `query` begins a word of what is searched. An empty query
        /// matches everything. Accents do not count ("fleche" finds "Flèche"), and a word in
        /// Japanese or Chinese, which has no spaces, is found inside another ("矢印" in
        /// "右矢印").
        func matches(_ query: String) -> Bool {
            return matches(words: Self.words(of: query))
        }

        func matches(words wanted: [String]) -> Bool {
            return wanted.allSatisfy { word in
                let isInside = word.unicodeScalars.contains(where: \.isIdeographOrKana)
                return searched.contains { isInside ? $0.contains(word) : $0.hasPrefix(word) }
            }
        }

        static func words(of text: String) -> [String] {
            return text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        }
    }

    struct Group: Equatable {
        /// The catalog key of the group's name.
        let titleKey: String
        let symbols: [Symbol]

        var title: String {
            return NSLocalizedString(titleKey, comment: "")
        }
    }

    private static func group(_ titleKey: String, _ symbols: [(String, String)]) -> Group {
        return Group(titleKey: titleKey, symbols: symbols.map { Symbol(name: $0.0, words: $0.1) })
    }

    /// Seven groups, each a whole number of rows of eight, "Common" first (with "No Icon"
    /// before it): what a shortcut most often does; then what the apps for pictures, drawing and film do. No symbol
    /// stands in two groups.
    static let groups: [Group] = [
        group("key-recorder-icon-group-common", [
            ("arrow.clockwise", "reload refresh redo"), ("arrow.uturn.backward", "undo back"),
            ("arrow.uturn.forward", "redo"), ("square.and.arrow.up", "share export upload"),
            ("magnifyingglass", "search find"), ("sidebar.left", "panel navigator"),
            ("plus.rectangle.on.rectangle", "new tab window"), ("xmark", "close cancel"),
            ("square.and.arrow.down", "save import download"), ("playpause", "play pause toggle"),
            ("lock", "private secure"), ("star", "favourite favorite rate"),
            ("trash", "delete remove bin"), ("doc.on.doc", "copy duplicate"), ("gearshape", "settings preferences"),
        ]),
        group("key-recorder-icon-group-design", [
            ("lasso", "select selection free"), ("crop", "trim cut frame"), ("crop.rotate", "straighten turn free transform"),
            ("arrow.left.and.right.righttriangle.left.righttriangle.right", "mirror reflect"),
            ("arrow.up.and.down.righttriangle.up.righttriangle.down", "mirror reflect"),
            ("rotate.left", "turn counterclockwise"), ("rotate.right", "turn clockwise"),
            ("skew", "distort transform slant perspective"), ("square.3.layers.3d", "stack merge new layer"),
            ("square.2.layers.3d", "stack merge layer"), ("square.stack.3d.up", "pile bring to front send to back forward assets"),
            ("rectangle.3.group", "objects ungroup combine"), ("align.horizontal.left", "arrange edge"),
            ("align.horizontal.center", "arrange middle"), ("align.horizontal.right", "arrange edge"),
            ("align.vertical.top", "arrange edge"), ("align.vertical.center", "arrange middle"),
            ("align.vertical.bottom", "arrange edge"), ("distribute.horizontal.center", "space evenly arrange"),
            ("distribute.vertical.center", "space evenly arrange"), ("eyedropper", "color picker sample"),
            ("paintbrush", "paint style format"), ("paintbrush.pointed", "paint draw fine"),
            ("paintpalette", "colors palette art"), ("swatchpalette", "colors library styles"),
            ("pencil.and.outline", "draw sketch annotate"), ("scribble.variable", "draw freehand pen"),
            ("eraser", "rubber delete clean"), ("bandage", "heal patch retouch repair clone stamp"),
            ("circle.dashed", "ellipse marquee mask select"), ("drop", "blur water ink saturation"),
            ("circle.lefthalf.filled", "contrast invert appearance gradient opacity transparency"), ("sun.max", "brightness light exposure day"),
            ("camera.filters", "effect look preset"), ("camera.aperture", "lens depth of field iris"),
            ("slider.vertical.3", "levels mixer equalizer adjust"), ("dial.low", "knob value hardness"),
            ("photo.stack", "images album gallery"), ("person.crop.rectangle", "portrait face id mask subject"),
            ("aspectratio", "size proportions canvas"), ("textformat", "font type letters"),
            ("textformat.size", "font bigger smaller type"), ("character.cursor.ibeam", "type insert caret tool"),
            ("ruler", "measure guides size"), ("grid", "guides snap table"), ("viewfinder", "focus frame scan capture"),
            ("rectangle.dashed", "frame artboard marquee"), ("square.on.circle", "component shapes combine pathfinder"),
            ("plus.square.on.square", "copy new another"), ("film", "video clip movie composition"),
            ("film.stack", "clips video library"), ("f.cursive", "fx function formula expression"),
            ("diamond", "animation marker shape rhombus"), ("timeline.selection", "range in out edit video"),
            ("waveform", "audio sound level"), ("captions.bubble", "subtitles closed cc text"),
            ("backward.frame", "previous step"), ("forward.frame", "next step"), ("gobackward.10", "rewind skip seconds"),
            ("goforward.10", "skip seconds"), ("repeat", "loop again cycle"),
            ("speedometer", "speed retime fast performance"),
            ("arrow.up.left.and.down.right.magnifyingglass", "zoom fit screen window all"), ("cube", "3d object model box"),
        ]),
        group("key-recorder-icon-group-arrows", [
            ("arrow.left", "back previous"), ("arrow.right", "forward next"), ("arrow.up", "top"), ("arrow.down", "bottom"),
            ("chevron.left", "back previous"), ("chevron.right", "forward next"),
            ("arrow.counterclockwise", "revert undo"), ("arrow.triangle.2.circlepath", "sync refresh update"),
            ("arrow.left.arrow.right", "swap switch"), ("arrow.up.arrow.down", "sort swap"),
            ("arrow.up.left.and.arrow.down.right", "full screen expand enlarge"),
            ("arrow.down.right.and.arrow.up.left", "shrink collapse exit"), ("arrowshape.turn.up.left", "reply"),
            ("arrowshape.turn.up.right", "forward share"), ("arrow.up.to.line", "top beginning start"),
            ("return", "enter newline"),
            ("arrow.up.and.down.and.arrow.left.and.right", "move drag pan position"),
            ("arrow.left.to.line", "start home beginning first"), ("arrow.right.to.line", "end last tab"),
            ("arrow.down.to.line", "bottom end last download"), ("chevron.up", "top previous collapse"),
            ("chevron.down", "bottom next expand"), ("arrow.up.right", "open external link outside"),
            ("arrow.triangle.branch", "git split merge fork"),
        ]),
        group("key-recorder-icon-group-editing", [
            ("pencil", "edit rename write"), ("square.and.pencil", "compose new edit"), ("scissors", "cut"),
            ("doc.on.clipboard", "paste"), ("plus", "add new"), ("minus", "remove"),
            ("checkmark", "done accept confirm"), ("square.dashed", "select selection marquee"),
            ("bold", "strong"), ("italic", "emphasis"), ("underline", ""), ("strikethrough", ""),
            ("list.bullet", "list"), ("text.alignleft", "align paragraph"), ("highlighter", "mark highlight"),
            ("wand.and.stars", "magic auto fix"),
            ("list.number", "ordered numbers"), ("checklist", "tasks to do reminders"),
            ("text.aligncenter", "center paragraph middle"), ("text.alignright", "right paragraph"),
            ("increase.indent", "tab nest right"), ("decrease.indent", "outdent left"),
            ("text.badge.plus", "insert line add"), ("text.magnifyingglass", "find replace look up"),
        ]),
        group("key-recorder-icon-group-files", [
            ("doc", "file document new"), ("folder", "open directory"), ("printer", "print"),
            ("plus.magnifyingglass", "zoom in"), ("minus.magnifyingglass", "zoom out"), ("link", "url"),
            ("paperclip", "attach"), ("bookmark", "favourite favorite"), ("tag", "label"), ("macwindow", "window"),
            ("sidebar.right", "inspector panel"), ("rectangle.split.2x1", "split columns"),
            ("square.grid.2x2", "grid overview"), ("rectangle.on.rectangle", "windows tabs"),
            ("eye", "show preview view"), ("eye.slash", "hide"),
            ("folder.badge.plus", "new directory create"), ("archivebox", "store pack zip box"),
            ("tray.and.arrow.down", "save inbox receive"), ("externaldrive", "disk volume backup eject"),
            ("doc.text", "page note file read"), ("tablecells", "spreadsheet rows columns cells"),
            ("chart.bar", "graph statistics data"), ("rectangle.split.3x1", "panes thirds layout"),
        ]),
        group("key-recorder-icon-group-media", [
            ("play", "start run"), ("pause", ""), ("stop", ""), ("backward", "rewind previous"),
            ("forward", "next skip"), ("record.circle", "record"), ("speaker.wave.2", "volume sound audio"),
            ("speaker.slash", "mute silence"), ("music.note", "song"), ("mic", "microphone"), ("mic.slash", "mute microphone"),
            ("web.camera", "webcam video camera call"), ("person.slash", "video camera off hide"), ("camera", "photo screenshot capture"),
            ("photo", "image picture"), ("envelope", "mail email"), ("paperplane", "send"),
            ("bubble.left", "message chat comment"), ("phone", "call"), ("bell", "notification alert"),
            ("bell.slash", "mute silence do not disturb"), ("person", "user account contact"),
            ("person.2", "people team share"), ("hand.raised", "stop raise"),
            ("phone.down", "end call leave"), ("headphones", "audio listen music"),
            ("backward.end", "previous beginning skip"), ("forward.end", "skip last"), ("heart", "love like favorite"),
            ("hand.thumbsup", "like approve good yes"), ("person.badge.plus", "invite add contact user"),
            ("flag", "mark important follow"),
        ]),
        group("key-recorder-icon-group-tools", [
            ("slider.horizontal.3", "adjust filter controls"), ("terminal", "console shell command"),
            ("chevron.left.forwardslash.chevron.right", "code source"), ("hammer", "build"),
            ("wrench.and.screwdriver", "tools fix"), ("ladybug", "bug debug"), ("command", "key"), ("keyboard", "keys"),
            ("bolt", "quick action run"), ("power", "off quit"), ("moon", "dark night"), ("lightbulb", "idea hint"),
            ("sparkles", "new ai magic"), ("calendar", "date event"), ("clock", "time history recent"),
            ("globe", "web browser language"),
            ("pin", "keep attach top"), ("timer", "countdown stopwatch"), ("key", "password unlock secret"),
            ("display", "screen monitor desktop"), ("questionmark.circle", "help support"),
            ("info.circle", "about details get info"), ("lock.open", "unlock open"), ("number", "hash tag channel pound"),
        ]),
    ]

    /// The catalog key of a symbol's readable name.
    static func readableNameKey(ofSymbol name: String) -> String {
        return "key-recorder-icon-name-" + name
    }

    /// What VoiceOver reads and the tool tip shows for the symbol `name`: its name in the
    /// catalog ("Reload arrow"); for a symbol outside the set (a settings file may name
    /// one), its words ("arrow clockwise").
    static func readableName(ofSymbol name: String) -> String {
        let key = readableNameKey(ofSymbol: name)
        let readable = NSLocalizedString(key, comment: "")
        return readable == key ? name.replacingOccurrences(of: ".", with: " ") : readable
    }

    /// What the listed actions that show a symbol are called in the language of the app, by
    /// the symbol: "Copy" under "doc.on.doc".
    static let actionNames: [String: String] = {
        var names: [String: [String]] = [:]
        for shortcut in SystemShortcut.allShortcuts.values {
            names[shortcut.symbolName, default: []].append(shortcut.localizedName)
        }
        return names.mapValues { $0.sorted().joined(separator: " ") }
    }()

    /// Every symbol of the set, in the order of the groups.
    static var all: [Symbol] {
        return groups.flatMap { $0.symbols }
    }

    /// The groups with only the symbols `query` finds; groups without any are left out.
    static func groups(matching query: String) -> [Group] {
        let words = Symbol.words(of: query)
        return groups.compactMap { group in
            let found = group.symbols.filter { $0.matches(words: words) }
            return found.isEmpty ? nil : Group(titleKey: group.titleKey, symbols: found)
        }
    }

    // MARK: The other symbols

    /// The names of `SymbolNames.txt` that are not in the set. Read once, with the words the
    /// search looks at (`prepareSearch`).
    static let more: [Symbol] = {
        guard let url = Bundle.main.url(forResource: "SymbolNames", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let chosen = Set(all.map(\.name))
        return text.split(separator: "\n").map(String.init).filter { !chosen.contains($0) }.map { Symbol(name: $0, words: moreWords[$0] ?? "") }
    }()

    /// Ordinary English words for some of them: what people call the thing, where Apple's name
    /// has another word for it.
    private static let moreWords: [String: String] = [
        "plus.forwardslash.minus": "calculator calculate math", "sum": "calculator total math", "function": "calculator math",
        "percent": "discount math", "cup.and.saucer": "coffee tea cafe break", "mug": "coffee tea drink",
        "banknote": "money cash pay", "dollarsign": "money price cost", "creditcard": "money pay payment bank card",
        "airplane.departure": "rocket launch takeoff travel", "airplane": "plane flight travel", "face.smiling": "smile emoji happy",
        "house": "home", "house.lodge": "home cabin", "car": "auto drive vehicle", "bicycle": "bike", "fuelpump": "gas petrol",
        "map": "location directions navigation", "mappin": "place location address", "cloud.sun": "weather forecast",
        "cloud": "weather", "cloud.rain": "weather", "umbrella": "weather rain", "snowflake": "weather winter cold",
        "flame": "fire hot", "gamecontroller": "game play joystick", "dice": "game random chance",
        "puzzlepiece": "game plugin add-on", "puzzlepiece.extension": "plugin add-on", "book": "read reading library",
        "newspaper": "news article read", "gift": "present", "cart": "shop shopping buy store", "bag": "shop shopping buy store",
        "fork.knife": "food eat restaurant lunch dinner", "takeoutbag.and.cup.and.straw": "food burger lunch",
        "wineglass": "drink bar", "birthday.cake": "party celebrate", "party.popper": "celebrate birthday",
        "bed.double": "sleep hotel room", "sofa": "couch furniture", "tree": "nature forest park", "leaf": "nature plant eco",
        "pawprint": "animal pet dog cat", "dumbbell": "fitness gym sport exercise", "figure.run": "sport fitness exercise",
        "trophy": "win award prize", "medal": "win award prize", "crown": "king queen premium", "graduationcap": "school study learn",
        "briefcase": "work job business", "building.2": "office city company", "building.columns": "bank museum university",
        "stethoscope": "doctor health medical", "pills": "medicine health", "theatermasks": "theater drama play",
        "alarm": "wake clock", "stopwatch": "time timer", "hourglass": "time wait", "wifi": "internet network wireless",
        "battery.100percent": "power charge", "qrcode": "scan code", "barcode": "scan price", "tortoise": "slow turtle",
        "hare": "fast rabbit quick", "tv": "television screen", "teddybear": "toy kids", "sunglasses": "cool summer vacation",
    ]

    /// Reads the other symbols ahead of the first letter that is typed, away from the main
    /// thread: about 2,000 names, taken apart into words. A letter then only compares.
    static func prepareSearch() {
        guard !isSearchPrepared else { return }
        isSearchPrepared = true
        DispatchQueue.global(qos: .userInitiated).async { _ = more }
    }
    /// (Main thread.)
    private static var isSearchPrepared = false

    /// Those of them that `query` finds by the words of their names, the shortest name
    /// first (the plain symbol before what is made of it); none for an empty query.
    static func more(matching query: String) -> [Symbol] {
        guard query.contains(where: { $0.isLetter || $0.isNumber }) else { return [] }
        let words = Symbol.words(of: query)
        return more.enumerated().filter { $0.element.matches(words: words) }
            .sorted { ($0.element.name.count, $0.offset) < ($1.element.name.count, $1.offset) }
            .map(\.element)
    }

    // MARK: Drawing an icon small

    /// `icon` as a picture `side` points high, for a row's pull-down or a button: the
    /// symbol, the typed character in `ink` (the label colour; an emoji in its own colours),
    /// or the user's picture (in `ink` too when it is in one color). Nil for a symbol this Mac
    /// does not have.
    static func image(of icon: ShortcutLabel.Icon, side: CGFloat = 16, ink: NSColor = .labelColor) -> NSImage? {
        switch icon {
        case .symbol(let name):
            guard ShortcutRingFace.hasSymbol(named: name) else { return nil }
            return NSImage(systemSymbolName: name, accessibilityDescription: nil)
        case .character(let text):
            let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                var size = side * 0.82
                var string = NSAttributedString()
                // (A wide character, an emoji with a long sequence, is made to fit.)
                for _ in 0..<2 {
                    string = NSAttributedString(string: text, attributes: [
                        .font: NSFont.systemFont(ofSize: size, weight: .medium), .foregroundColor: ink,
                    ])
                    let width = string.size().width
                    guard width > rect.width, width > 0 else { break }
                    size *= rect.width / width
                }
                let measured = string.size()
                string.draw(at: NSPoint(x: rect.midX - measured.width / 2, y: rect.midY - measured.height / 2))
                return true
            }
            return image
        case .picture(let picture):
            guard let shown = ShortcutPictureMaker.image(of: picture) else { return nil }
            let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
                ShortcutPictureMaker.draw(shown, in: rect, ink: ink)
                return true
            }
            // (One in one color is tinted by the control it stands in, as a symbol is.)
            image.isTemplate = shown.isTemplate
            return image
        }
    }
}

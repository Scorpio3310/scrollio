import XCTest
@testable import Scrollio_Debug

// "Open Web Address…" and "Run Shortcut": the two kinds of `OpenTargetPayload` they store,
// what a version without them reads, the list of the Shortcuts app's shortcuts, the menus,
// the popover, the rows, the ring, the run and the sheet before an import.

private func trigger(_ code: UInt16 = 3, _ type: EventType = .mouse) -> RecordedEvent {
    return RecordedEvent(type: type, code: code, modifiers: 0, displayComponents: ["🖱4"], deviceFilter: nil)
}

private func json(_ value: some Encodable) throws -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    return String(decoding: try encoder.encode(value), as: UTF8.self)
}

private func url(_ text: String) -> URL {
    return URL(string: text)!
}

// MARK: - What is stored, and what reads it

final class OpenTargetAddressTests: XCTestCase {

    func testWhatIsTypedReadsAsAnAddressOrSaysWhyNot() {
        typealias Typed = OpenTargetPayload.TypedAddress
        let cases: [(String, Typed)] = [
            ("", .empty),
            ("   \n", .empty),
            ("example.com", .address(url("https://example.com"))),
            (" https://example.com/docs \n", .address(url("https://example.com/docs"))),
            ("http://example.com", .address(url("http://example.com"))),
            ("localhost:3000", .address(url("https://localhost:3000"))),
            ("localhost:3000/page", .address(url("https://localhost:3000/page"))),
            ("example.com:8080/docs", .address(url("https://example.com:8080/docs"))),
            ("mailto:name@example.com", .address(url("mailto:name@example.com"))),
            ("obsidian://open?vault=Notes", .address(url("obsidian://open?vault=Notes"))),
            // A number after one of these is who to call, not a port.
            ("tel:5551234", .address(url("tel:5551234"))),
            ("sms:5551234", .address(url("sms:5551234"))),
            ("FaceTime:5551234", .address(url("FaceTime:5551234"))),
            ("facetime-audio:5551234", .address(url("facetime-audio:5551234"))),
            ("tel:+15551234", .address(url("tel:+15551234"))),
            ("tel:", .invalid),
            ("x-apple.systempreferences:com.apple.preference.security",
             .address(url("x-apple.systempreferences:com.apple.preference.security"))),
            ("file:///Users/someone/a.pdf", .file),
            ("FILE:///tmp/a.pdf", .file),
            ("https://", .invalid),
            ("https:", .invalid),
            ("mailto:", .invalid),
            ("exa mple.com", .invalid),
            ("https://example.com/a b", .invalid),
            ("https://example.com/\u{7}", .invalid),
            (String(repeating: "a", count: OpenTargetPayload.maximumLength) + ".com", .invalid),
        ]
        for (typed, expected) in cases {
            XCTAssertEqual(OpenTargetPayload.reading(typedAddress: typed), expected, typed)
        }
    }

    func testASchemeIsNoHostWithItsPort() {
        XCTAssertTrue(OpenTargetPayload.hasScheme("mailto:x@example.com"))
        XCTAssertTrue(OpenTargetPayload.hasScheme("obsidian://open"))
        XCTAssertTrue(OpenTargetPayload.hasScheme("x-apple.systempreferences:com.apple"))
        XCTAssertFalse(OpenTargetPayload.hasScheme("localhost:3000"))
        XCTAssertFalse(OpenTargetPayload.hasScheme("example.com:8080/docs"))
        XCTAssertFalse(OpenTargetPayload.hasScheme("example.com"))
        XCTAssertFalse(OpenTargetPayload.hasScheme("example.com/a:b"), "a path is no scheme")
        XCTAssertFalse(OpenTargetPayload.hasScheme("1password:x"), "a scheme begins with a letter")
    }

    func testAnAddressIsShownShortAndWithItsSymbol() {
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("https://www.example.com/docs/")), "example.com/docs")
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("https://example.com")), "example.com")
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("https://example.com/")), "example.com")
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("http://localhost:3000/a")), "localhost:3000/a")
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("mailto:name@example.com?subject=Hi")), "name@example.com")
        XCTAssertEqual(OpenTargetPayload.shownAddress(url("obsidian://open?vault=Notes")), "obsidian://open?vault=Notes")
        XCTAssertEqual(OpenTargetPayload.symbolName(ofAddress: url("https://example.com")), "globe")
        XCTAssertEqual(OpenTargetPayload.symbolName(ofAddress: url("mailto:a@b.c")), "envelope")
        XCTAssertEqual(OpenTargetPayload.symbolName(ofAddress: url("obsidian://open")), "link")
        for symbol in ["globe", "envelope", "link", OpenTargetPayload.shortcutSymbolName] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }

    func testAnAddressAndAShortcutHoldOnlyTheirPath() {
        let address = OpenTargetPayload(path: "https://example.com", bundleID: "com.apple.Safari", arguments: "--x", kind: .url)
        XCTAssertNil(address.bundleID)
        XCTAssertEqual(address.arguments, "")
        let shortcut = OpenTargetPayload(path: "Make GIF", bundleID: "x", arguments: "y", kind: .shortcut)
        XCTAssertNil(shortcut.bundleID)
        XCTAssertEqual(shortcut.arguments, "")
        // The kinds of before keep theirs.
        let script = OpenTargetPayload(path: "/bin/x.sh", bundleID: "x", arguments: "--all", kind: .script)
        XCTAssertEqual(script.arguments, "--all")
        XCTAssertNil(script.bundleID)

        XCTAssertEqual(OpenTargetPayload.address(url("https://example.com/docs")).plainName, "example.com/docs")
        XCTAssertEqual(OpenTargetPayload.address(url("https://example.com/docs")).symbolName, "globe")
        XCTAssertEqual(OpenTargetPayload.shortcut(named: "Make GIF").plainName, "Make GIF")
        XCTAssertEqual(OpenTargetPayload.shortcut(named: "Make GIF").symbolName, "square.2.layers.3d")
        XCTAssertNil(OpenTargetPayload(path: "/Applications/Notes.app", bundleID: nil, arguments: "", kind: .application).symbolName)
        XCTAssertEqual(OpenTargetPayload(path: "/Applications/Notes.app", bundleID: nil, arguments: "", kind: .application).plainName, "Notes")
        XCTAssertFalse(OpenTargetKind.url.isFile)
        XCTAssertFalse(OpenTargetKind.shortcut.isFile)
        XCTAssertTrue([OpenTargetKind.application, .script, .file].allSatisfy(\.isFile))
    }

    func testAShortcutsNameIsAnyTextOnOneLine() {
        XCTAssertTrue(OpenTargetPayload.isShortcutName("Make GIF"))
        XCTAssertTrue(OpenTargetPayload.isShortcutName("-starts with a dash"))
        XCTAssertTrue(OpenTargetPayload.isShortcutName("Ünïcödé 🎬"))
        XCTAssertFalse(OpenTargetPayload.isShortcutName(""))
        XCTAssertFalse(OpenTargetPayload.isShortcutName("   "))
        XCTAssertFalse(OpenTargetPayload.isShortcutName("two\nlines"))
        XCTAssertFalse(OpenTargetPayload.isShortcutName("tab\there"))
        XCTAssertFalse(OpenTargetPayload.isShortcutName("two\u{2028}lines"))
        XCTAssertFalse(OpenTargetPayload.isShortcutName("turned \u{202E}around"), "the row would read backwards")
        XCTAssertFalse(OpenTargetPayload.isShortcutName(String(repeating: "a", count: OpenTargetPayload.maximumLength + 1)))
    }

    /// The joiner inside an emoji (and a flag's tags) is a "control character" to
    /// Foundation: such a shortcut was missing from "Run Shortcut" without a word, and one
    /// stored by hand was not read.
    func testAShortcutNamedWithAJoinedEmojiIsListedAndRead() throws {
        for name in ["\u{1F469}\u{200D}\u{1F4BB} Work", "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467} Family", "\u{2764}\u{FE0F}\u{200D}\u{1F525}",
                     "\u{1F3F4}\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F} England"] {
            XCTAssertTrue(OpenTargetPayload.isShortcutName(name), name)
            XCTAssertEqual(AppleShortcuts.sorted([name]), [name], "offered")
            let stored = try JSONEncoder().encode(OpenTargetPayload.shortcut(named: name))
            XCTAssertEqual(try JSONDecoder().decode(OpenTargetPayload.self, from: stored).path, name, "read back as it is")
        }
    }

    // MARK: Frozen

    /// The two kinds are stored as these words, the address or the name under "path",
    /// forever. The JSON is written here by hand, never derived from production code.
    func testTheNewKindsAreStoredUnderFrozenNames() throws {
        XCTAssertEqual(OpenTargetKind.url.rawValue, "url")
        XCTAssertEqual(OpenTargetKind.shortcut.rawValue, "shortcut")
        XCTAssertEqual(try json(OpenTargetPayload.address(url("https://example.com/docs"))),
                       #"{"arguments":"","kind":"url","path":"https:\/\/example.com\/docs"}"#)
        XCTAssertEqual(try json(OpenTargetPayload.shortcut(named: "Make GIF")),
                       #"{"arguments":"","kind":"shortcut","path":"Make GIF"}"#)
        // And read back.
        let address = try JSONDecoder().decode(OpenTargetPayload.self, from: Data(#"{"arguments":"","kind":"url","path":"mailto:a@b.c"}"#.utf8))
        XCTAssertEqual(address, .address(url("mailto:a@b.c")))
        let shortcut = try JSONDecoder().decode(OpenTargetPayload.self, from: Data(#"{"arguments":"","kind":"shortcut","path":"Make GIF"}"#.utf8))
        XCTAssertEqual(shortcut, .shortcut(named: "Make GIF"))
    }

    /// What 1.1.4 and before stored is written as before, byte for byte.
    func testTheKindsOfBeforeAreWrittenAsBefore() throws {
        let stored = [
            #"{"arguments":"","bundleID":"com.apple.Notes","kind":"application","path":"\/Applications\/Notes.app"}"#,
            #"{"arguments":"--all","kind":"script","path":"\/Users\/someone\/bin\/sync.sh"}"#,
            #"{"arguments":"","kind":"file","path":"\/Users\/someone\/a.pdf"}"#,
        ]
        for text in stored {
            let payload = try JSONDecoder().decode(OpenTargetPayload.self, from: Data(text.utf8))
            XCTAssertEqual(try json(payload), text)
        }
    }

    /// An address that cannot be opened, or a shortcut without a name, is not read: such a
    /// binding is kept as stored and runs nothing, as one of a kind this version does not
    /// know.
    func testAStoredAddressOrNameThatCannotRunIsNotRead() {
        for text in [
            #"{"arguments":"","kind":"url","path":""}"#,
            #"{"arguments":"","kind":"url","path":"exa mple.com"}"#,
            #"{"arguments":"","kind":"url","path":"file:\/\/\/etc\/hosts"}"#,
            #"{"arguments":"","kind":"shortcut","path":""}"#,
            #"{"arguments":"","kind":"shortcut","path":"a\nb"}"#,
            #"{"arguments":"","kind":"somethingNewer","path":"x"}"#,
        ] {
            XCTAssertThrowsError(try JSONDecoder().decode(OpenTargetPayload.self, from: Data(text.utf8)), text)
        }
    }
}

// MARK: - What a version without them reads (1.1.4)

/// 1.1.4's `OpenTargetKind` had three cases, and its code is this version's but for the
/// two new kinds (`git diff v1.1.4` before them). So what 1.1.4 does with a binding that
/// opens an address is what this version does with a kind it does not know: the canary
/// below. It must never crash, drop another binding, or lose the binding it cannot read.
final class OpenTargetKindCanaryTests: XCTestCase {

    /// 1.1.4's kinds, frozen.
    private enum KindOf114: String, Decodable {
        case application, script, file
    }

    private struct PayloadOf114: Decodable {
        let path: String
        let arguments: String
        let kind: KindOf114
    }

    private static let copy = #"{"createdAt":700000000,"id":"0B9C2C9E-6C51-4A57-9C2E-8E2B1E4C1A11","isEnabled":true,"#
        + #""systemShortcutName":"copy","triggerEvent":{"code":4,"modifiers":0,"type":"mouse"}}"#

    private static func binding(kind: String, path: String, id: String = "0B9C2C9E-6C51-4A57-9C2E-8E2B1E4C1A12") -> String {
        return #"{"createdAt":700000001,"id":""# + id + #"","isEnabled":true,"#
            + #""openTarget":{"arguments":"","kind":""# + kind + #"","path":""# + path + #""},"#
            + #""systemShortcutName":"openTarget","triggerEvent":{"code":5,"modifiers":0,"type":"mouse"}}"#
    }

    func testVersion114CannotReadTheNewKinds() throws {
        for (kind, path) in [("url", #"https:\/\/example.com"#), ("shortcut", "Make GIF")] {
            let text = #"{"arguments":"","kind":""# + kind + #"","path":""# + path + #""}"#
            XCTAssertThrowsError(try JSONDecoder().decode(PayloadOf114.self, from: Data(text.utf8)), kind)
            // This version reads it.
            XCTAssertNoThrow(try JSONDecoder().decode(OpenTargetPayload.self, from: Data(text.utf8)), kind)
        }
    }

    /// Buttons: a binding of a kind the version does not know is kept as it was stored,
    /// after the others, and written back so; the others are read as always. It runs
    /// nothing and no row shows it.
    func testAButtonOfAKindNotKnownIsKeptAndTheOthersRead() throws {
        let unknown = Self.binding(kind: "somethingNewer", path: #"https:\/\/example.com"#)
        let stored = "[" + Self.copy + "," + unknown + "]"
        let result = Options.decodeButtonBindingsWithUnknowns(from: Data(stored.utf8))
        XCTAssertEqual(result.bindings.map(\.systemShortcutName), ["copy"])
        XCTAssertEqual(result.unknownElements.count, 1)
        let kept = try XCTUnwrap(result.unknownElements.first as? NSDictionary)
        XCTAssertEqual(kept, try JSONSerialization.jsonObject(with: Data(unknown.utf8)) as? NSDictionary, "kept as stored")

        // This version reads the same list with an address and a shortcut, nothing set aside.
        let current = "[" + Self.copy + "," + Self.binding(kind: "url", path: #"https:\/\/example.com"#) + ","
            + Self.binding(kind: "shortcut", path: "Make GIF", id: "0B9C2C9E-6C51-4A57-9C2E-8E2B1E4C1A13") + "]"
        let read = Options.decodeButtonBindingsWithUnknowns(from: Data(current.utf8))
        XCTAssertEqual(read.bindings.count, 3)
        XCTAssertTrue(read.unknownElements.isEmpty)
        XCTAssertEqual(read.bindings[1].openTarget, .address(url("https://example.com")))
        XCTAssertEqual(read.bindings[2].openTarget, .shortcut(named: "Make GIF"))
        XCTAssertTrue(StoredAction.isKnown(read.bindings[1]))
        XCTAssertTrue(StoredAction.isKnown(read.bindings[2]))
        // Written as stored.
        XCTAssertEqual(try json(read.bindings), current)
    }

    /// An app's own buttons: the same. The binding of a kind not known is kept as stored
    /// and written back after the others at the next save.
    func testAnAppsOwnButtonOfAKindNotKnownIsKeptForTheNextSave() throws {
        let unknown = Self.binding(kind: "somethingNewer", path: "x")
        let entry = #"{"path":"\/Applications\/A.app","buttons":{"binding":["# + Self.copy + "," + unknown + "]}}"
        let read = try JSONDecoder().decode(Application.self, from: Data(entry.utf8))
        XCTAssertEqual(read.ownButtonBindings.map(\.systemShortcutName), ["copy"])
        let object = try JSONSerialization.jsonObject(with: try JSONEncoder().encode(read)) as? [String: Any]
        let list = try XCTUnwrap((object?["buttons"] as? [String: Any])?["binding"] as? [NSDictionary])
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.last, try JSONSerialization.jsonObject(with: Data(unknown.utf8)) as? NSDictionary, "kept as stored")
    }

    /// The Shortcut Ring: a place of a kind not known reads as an empty place, the others
    /// as they are. (That place is lost only if that version then writes the ring.)
    func testARingPlaceOfAKindNotKnownIsEmptyAndTheOthersStay() throws {
        let stored = #"{"freezePointer":false,"places":[{"action":"copy"},"#
            + #"{"action":"openTarget","openTarget":{"arguments":"","kind":"somethingNewer","path":"x"}},"#
            + #"{"action":"openTarget","openTarget":{"arguments":"","kind":"url","path":"https:\/\/example.com"}},"#
            + #"{"action":"openTarget","openTarget":{"arguments":"","kind":"shortcut","path":"Make GIF"}},"#
            + #"{"action":""},{"action":""},{"action":""},{"action":"paste"}]}"#
        let ring = Options.decodeShortcutRingSettings(Data(stored.utf8))
        XCTAssertEqual(ring[0].action, "copy")
        XCTAssertTrue(ring[1].isEmpty, "not known: empty")
        XCTAssertEqual(ring[2].openTarget, .address(url("https://example.com")))
        XCTAssertEqual(ring[3].openTarget, .shortcut(named: "Make GIF"))
        XCTAssertEqual(ring[7].action, "paste")
    }

    /// A settings file with a kind not known leaves that binding out and counts it; the
    /// others come in. (1.1.4 does so with a file that holds an address or a shortcut.)
    func testASettingsFileWithAKindNotKnownLeavesOnlyThatOut() throws {
        let settings = #""buttonBindings":["# + Self.copy + "," + Self.binding(kind: "somethingNewer", path: "x") + "]"
        let file = Data((#"{"format":"scrollio-settings","formatVersion":1,"settings":{"# + settings + "}}").utf8)
        let contents = try SettingsFile.read(file).get()
        XCTAssertEqual(contents.bindings?.map(\.systemShortcutName), ["copy"])
        XCTAssertEqual(contents.leftOutCount, 1)
        XCTAssertTrue(contents.launchActions.isEmpty)
    }
}

// MARK: - The shortcuts of the Shortcuts app

final class AppleShortcutsTests: XCTestCase {

    func testTheListIsTheToolsLinesOnceEachInFindersOrder() {
        XCTAssertEqual(AppleShortcuts.names(inListing: "B\nA 10\r\nA 2\n\n"), ["B", "A 10", "A 2"])
        XCTAssertEqual(AppleShortcuts.sorted(["B", "A 10", "A 2", "A 2", "", "  ", "a"]), ["a", "A 2", "A 10", "B"])
        XCTAssertEqual(AppleShortcuts.toolPath, "/usr/bin/shortcuts")
    }

    func testARefreshReplacesTheListAndCallsBack() {
        var answer: [String]? = ["Zip", "Make GIF"]
        let library = AppleShortcuts(lister: { answer }, runsInBackground: false)
        XCTAssertEqual(library.listing, .unknown)
        XCTAssertNil(library.names)
        var called = 0
        library.refresh { called += 1 }
        XCTAssertEqual(library.listing, .names(["Make GIF", "Zip"]))
        XCTAssertEqual(called, 1)
        answer = nil
        library.refresh()
        XCTAssertEqual(library.listing, .unavailable)
        XCTAssertNil(library.names)
        answer = []
        library.refresh()
        XCTAssertEqual(library.names, [])
    }

    func testAListingInTheBackgroundAnswersOnTheMainThread() {
        let answered = expectation(description: "answered")
        let library = AppleShortcuts(lister: {
            XCTAssertFalse(Thread.isMainThread)
            return ["One"]
        })
        library.refresh {
            XCTAssertTrue(Thread.isMainThread)
            answered.fulfill()
        }
        XCTAssertTrue(library.isListing)
        // A second ask while the first is under way waits for it.
        library.refresh()
        wait(for: [answered], timeout: 5)
        XCTAssertEqual(library.names, ["One"])
        XCTAssertFalse(library.isListing)
    }

    /// Under XCTest the Shortcuts app's tool is never started: the list is empty.
    func testTheToolIsNotStartedInTests() {
        XCTAssertEqual(AppleShortcuts.toolLister(), [])
    }

    private final class Target: NSObject {
        var chosen: [String] = []
        @objc func choose(_ sender: NSMenuItem) {
            chosen.append((sender.representedObject as? RunShortcutChoice)?.name ?? "?")
        }
    }

    func testTheSubmenuListsTheShortcutsAndTicksTheOneTheRowRuns() throws {
        let target = Target()
        let menu = RunShortcutMenu(target: target, action: #selector(Target.choose(_:)))
        var answer: [String]? = []
        menu.library = AppleShortcuts(lister: { answer }, runsInBackground: false)
        menu.chosenName = { "Zip" }

        menu.fill()
        XCTAssertEqual(menu.items.map(\.title), ["Loading Shortcuts…"], "before the first answer")
        XCTAssertFalse(menu.items[0].isEnabled)

        menu.menuNeedsUpdate(menu)
        XCTAssertEqual(menu.items.map(\.title), ["No Shortcuts"])
        XCTAssertFalse(menu.items[0].isEnabled)

        answer = nil
        menu.menuNeedsUpdate(menu)
        XCTAssertEqual(menu.items.map(\.title), ["Shortcuts Can't Be Listed"])

        answer = ["Zip", "Make GIF"]
        menu.menuNeedsUpdate(menu)
        XCTAssertEqual(menu.items.map(\.title), ["Make GIF", "Zip"])
        XCTAssertEqual(menu.items.map(\.state), [.off, .on])
        XCTAssertTrue(menu.items.allSatisfy { $0.isEnabled && $0.keyEquivalent.isEmpty })
        let item = menu.items[0]
        _ = (item.target as AnyObject?)?.perform(item.action, with: item)
        XCTAssertEqual(target.chosen, ["Make GIF"])
        XCTAssertTrue(menu.delegate === menu)
    }

    /// The list that answers while the submenu is open replaces what it showed.
    func testAnAnswerWhileTheSubmenuIsOpenIsShown() {
        let menu = RunShortcutMenu(target: NSObject(), action: NSSelectorFromString("noop:"))
        let answered = expectation(description: "answered")
        let library = AppleShortcuts(lister: { ["Later"] })
        menu.library = library
        menu.menuWillOpen(menu)
        menu.menuNeedsUpdate(menu)
        XCTAssertEqual(menu.items.map(\.title), ["Loading Shortcuts…"])
        library.refresh { answered.fulfill() }
        wait(for: [answered], timeout: 5)
        XCTAssertEqual(menu.items.map(\.title), ["Later"])
        menu.menuDidClose(menu)
        XCTAssertFalse(menu.isOpen)
    }
}

// MARK: - The menus, the popover, the rows and the ring

final class OpenAddressAndShortcutPreferencesTests: XCTestCase {

    private func item(_ marker: String, in menu: NSMenu?) -> NSMenuItem? {
        return menu?.items.first { $0.representedObject as? String == marker }
    }

    func testEveryActionMenuOffersAnAddressAndAShortcutAfterOpenAppOrFile() throws {
        for forRingPlace in [false, true] {
            let menu = NSMenu()
            ShortcutManager.buildShortcutMenu(
                into: menu, target: NSObject(), action: NSSelectorFromString("noop:"), showLogiActions: false,
                forRingPlace: forRingPlace
            )
            let markers = menu.items.map { $0.representedObject as? String }
            let open = try XCTUnwrap(markers.firstIndex(of: ShortcutManager.MenuMarker.openTarget))
            XCTAssertEqual(markers[open + 1], ShortcutManager.MenuMarker.openAddress)
            XCTAssertEqual(markers[open + 2], ShortcutManager.MenuMarker.runShortcut)
            XCTAssertEqual(markers[open + 3], ShortcutManager.MenuMarker.keyboardShortcut)
            let address = menu.items[open + 1]
            XCTAssertEqual(address.title, "Open Web Address…")
            XCTAssertNil(address.submenu)
            let run = menu.items[open + 2]
            XCTAssertEqual(run.title, "Run Shortcut")
            XCTAssertTrue(run.submenu is RunShortcutMenu)
            XCTAssertNotNil(run.image)
        }
    }

    func testChoosingAShortcutStoresItAndTheRowShowsIt() throws {
        let pullDown = ButtonActionPullDown(binding: ButtonBinding(triggerEvent: trigger(), systemShortcutName: "copy"))
        var chosen: [OpenTargetPayload] = []
        pullDown.onOpenTargetChosen = { chosen.append($0) }
        pullDown.onShortcutSelected = { _ in XCTFail("no listed action, and never No Action") }
        let run = try XCTUnwrap(pullDown.runShortcutMenu)
        run.library = AppleShortcuts(lister: { ["Make GIF"] }, runsInBackground: false)
        run.menuNeedsUpdate(run)
        let gif = try XCTUnwrap(run.items.first)
        XCTAssertTrue(gif.target === pullDown)
        pullDown.shortcutSelected(gif)

        XCTAssertEqual(chosen, [.shortcut(named: "Make GIF")])
        XCTAssertEqual(pullDown.binding.openTarget, .shortcut(named: "Make GIF"))
        XCTAssertEqual(pullDown.shortcutName, "Make GIF")
        let shown = ActionDisplayResolver().resolve(state: CellActionState(binding: pullDown.binding))
        XCTAssertEqual(shown.title, "Make GIF")
        XCTAssertEqual(shown.symbolName, "square.2.layers.3d")

        // Opened again: "Run Shortcut" has the dash, the shortcut the tick.
        let menu = try XCTUnwrap(pullDown.menu)
        pullDown.menuWillOpen(menu)
        XCTAssertEqual(pullDown.shownActionItem?.item, pullDown.runShortcutItem)
        XCTAssertEqual(pullDown.runShortcutItem?.state, .mixed)
        run.menuNeedsUpdate(run)
        XCTAssertEqual(run.items.first?.state, .on)
        // The item that holds the submenu changes nothing by itself.
        pullDown.shortcutSelected(try XCTUnwrap(pullDown.runShortcutItem))
        XCTAssertEqual(chosen.count, 1)
    }

    func testOpenWebAddressAsksForTheAddressAtThePullDown() throws {
        let pullDown = ButtonActionPullDown(binding: ButtonBinding(triggerEvent: trigger(), systemShortcutName: "copy"))
        var shown: [(WebAddressPopover, NSView, String?)] = []
        pullDown.presentWebAddress = { shown.append(($0, $1, $2)) }
        var chosen: [OpenTargetPayload] = []
        pullDown.onOpenTargetChosen = { chosen.append($0) }
        pullDown.onShortcutSelected = { _ in XCTFail("no listed action, and never No Action") }

        pullDown.shortcutSelected(try XCTUnwrap(item(ShortcutManager.MenuMarker.openAddress, in: pullDown.menu)))
        XCTAssertEqual(shown.count, 1)
        XCTAssertTrue(shown[0].1 === pullDown)
        XCTAssertNil(shown[0].2, "nothing to start from")
        XCTAssertEqual(pullDown.binding.systemShortcutName, "copy", "nothing changes before Done")

        // Done.
        let popover = shown[0].0
        popover.makeContent(existing: nil)
        popover.textDidChange(to: "example.com/docs")
        popover.doneChosen()
        XCTAssertEqual(chosen, [.address(url("https://example.com/docs"))])
        XCTAssertNil(pullDown.webAddressPopover)
        XCTAssertEqual(ActionDisplayResolver().resolve(state: CellActionState(binding: pullDown.binding)).title, "example.com/docs")

        // Asked again: the address is in the field; "Open Web Address…" has the tick.
        let menu = try XCTUnwrap(pullDown.menu)
        pullDown.menuWillOpen(menu)
        XCTAssertEqual(pullDown.shownActionItem?.item, item(ShortcutManager.MenuMarker.openAddress, in: menu))
        XCTAssertEqual(item(ShortcutManager.MenuMarker.openAddress, in: menu)?.state, .on)
        pullDown.shortcutSelected(try XCTUnwrap(item(ShortcutManager.MenuMarker.openAddress, in: menu)))
        XCTAssertEqual(shown.last?.2, "https://example.com/docs")

        // Cancel, and the pane going away, change nothing.
        shown.last?.0.cancelChosen()
        XCTAssertNil(pullDown.webAddressPopover)
        pullDown.shortcutSelected(try XCTUnwrap(item(ShortcutManager.MenuMarker.openAddress, in: menu)))
        XCTAssertNotNil(pullDown.webAddressPopover)
        pullDown.cancelShortcutRecording()
        XCTAssertNil(pullDown.webAddressPopover)
        XCTAssertEqual(chosen.count, 1)
    }

    func testThePopoverSaysWhatWillOpenAndDoneWaitsForAnAddress() throws {
        let popover = WebAddressPopover()
        var committed: [URL] = []
        var cancelled = 0
        popover.onCommit = { committed.append($0) }
        popover.onCancel = { cancelled += 1 }
        popover.makeContent(existing: "mailto:a@b.c")
        XCTAssertEqual(popover.titleLabel?.stringValue, "Open Web Address")
        XCTAssertEqual(popover.field?.stringValue, "mailto:a@b.c")
        XCTAssertEqual(popover.line?.stringValue, "Opens mailto:a@b.c")
        XCTAssertEqual(popover.doneButton?.isEnabled, true)
        XCTAssertEqual(popover.doneButton?.keyEquivalent, "\r")

        popover.textDidChange(to: "")
        XCTAssertEqual(popover.line?.stringValue, NSLocalizedString("open-target-address-hint", comment: ""))
        XCTAssertEqual(popover.doneButton?.isEnabled, false)
        popover.doneChosen()
        XCTAssertTrue(committed.isEmpty)

        popover.textDidChange(to: "exa mple")
        XCTAssertEqual(popover.line?.stringValue, "This is not an address that can be opened.")
        XCTAssertEqual(popover.doneButton?.isEnabled, false)
        popover.textDidChange(to: "file:///etc/hosts")
        XCTAssertEqual(popover.line?.stringValue, "To open a file, choose Open App or File… instead.")
        XCTAssertEqual(popover.doneButton?.isEnabled, false)

        popover.textDidChange(to: "localhost:3000")
        XCTAssertEqual(popover.line?.stringValue, "Opens https://localhost:3000")
        popover.doneChosen()
        XCTAssertEqual(committed, [url("https://localhost:3000")])
        popover.cancelChosen()
        XCTAssertEqual(cancelled, 1)
    }

    /// "Open App or File…" on a row that opens an address starts empty: an address is no
    /// file to show.
    func testOpenAppOrFileDoesNotTakeAnAddressAsAFile() {
        XCTAssertNil(OpenTargetConfigPopover.startingPoint(for: .address(url("https://example.com"))))
        XCTAssertNil(OpenTargetConfigPopover.startingPoint(for: .shortcut(named: "Make GIF")))
        XCTAssertNil(OpenTargetConfigPopover.startingPoint(for: nil))
        let file = OpenTargetPayload(path: "/tmp/a.pdf", bundleID: nil, arguments: "", kind: .file)
        XCTAssertEqual(OpenTargetConfigPopover.startingPoint(for: file), file)
    }

    func testTheRingShowsAnAddressAndAShortcutWithTheirSymbolAndNoLookOnDisk() {
        let address = ShortcutRingPlace(openTarget: .address(url("https://www.example.com/docs")))
        let shortcut = ShortcutRingPlace(openTarget: .shortcut(named: "Make GIF"))
        for looksOnDisk in [false, true] {
            let a = ShortcutRingFace.place(address, looksOnDisk: looksOnDisk)
            XCTAssertEqual(a.title, "example.com/docs")
            XCTAssertEqual(a.symbolName, "globe")
            XCTAssertFalse(a.isEmpty)
            let s = ShortcutRingFace.place(shortcut, looksOnDisk: looksOnDisk)
            XCTAssertEqual(s.title, "Make GIF")
            XCTAssertEqual(s.symbolName, "square.2.layers.3d")
        }
        var ring = ShortcutRingSettings.default
        ring[1] = address
        ring[2] = shortcut
        XCTAssertFalse(ring.opensSomething, "nothing on disk to look at")
        XCTAssertNotNil(ShortcutRingFace.InSteps(ring).whole, "the face is whole at once")
        ring[3] = ShortcutRingPlace(openTarget: OpenTargetPayload(path: "/Applications/Notes.app", bundleID: nil, arguments: "", kind: .application))
        XCTAssertTrue(ring.opensSomething)
        XCTAssertNil(ShortcutRingFace.InSteps(ring).whole)
        XCTAssertEqual(ShortcutRingController.logName(of: address), "an address to open")
        XCTAssertEqual(ShortcutRingController.logName(of: shortcut), "a shortcut of the Shortcuts app")
    }
}

// MARK: - Running them

final class OpenAddressAndShortcutRunTests: XCTestCase {

    private final class Recorded {
        private let lock = NSLock()
        private var launches: [ScriptLaunch] = []
        private var addresses: [URL] = []
        func add(_ launch: ScriptLaunch) { lock.lock(); launches.append(launch); lock.unlock() }
        func add(_ address: URL) { lock.lock(); addresses.append(address); lock.unlock() }
        var allLaunches: [ScriptLaunch] { lock.lock(); defer { lock.unlock() }; return launches }
        var allAddresses: [URL] { lock.lock(); defer { lock.unlock() }; return addresses }
    }

    private func waitFor(_ condition: () -> Bool, seconds: TimeInterval = 5) {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
    }

    override func tearDown() {
        ToastManager.shared.testingRemoveAll()
        super.tearDown()
    }

    func testAShortcutRunsByItsNameWithTheShortcutsTool() {
        let home = URL(fileURLWithPath: "/Users/someone")
        let launch = ShortcutExecutor.shortcutLaunch(
            named: "-Make GIF", environment: ["PATH": "/usr/bin", "DYLD_INSERT_LIBRARIES": "x"], home: home
        )
        XCTAssertEqual(launch.executable.path, "/usr/bin/shortcuts")
        XCTAssertEqual(launch.arguments, ["run", "--", "-Make GIF"], "a name that begins with a dash is a name")
        XCTAssertEqual(launch.environment, ["PATH": "/usr/bin"])
        XCTAssertEqual(launch.workingDirectory, home)
    }

    func testNothingRunsOrOpensUnlessATestAsks() {
        let executor = ShortcutExecutor()
        XCTAssertFalse(executor.opensTargets)
        let recorded = Recorded()
        executor.scriptLauncher = { launch, _ in recorded.add(launch) }
        executor.addressOpener = { address, done in recorded.add(address); done(.opened) }
        _ = executor.execute(action: .openTarget(payload: .shortcut(named: "Make GIF")), phase: .down)
        _ = executor.execute(action: .openTarget(payload: .address(url("https://example.com"))), phase: .down)
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertTrue(recorded.allLaunches.isEmpty)
        XCTAssertTrue(recorded.allAddresses.isEmpty)
    }

    func testAPressRunsTheShortcutAndAFailureSoonAfterIsTold() throws {
        let executor = ShortcutExecutor()
        executor.opensTargets = true
        let recorded = Recorded()
        executor.scriptLauncher = { launch, ended in
            recorded.add(launch)
            ended(1, false)
        }
        // The Shortcuts app has no shortcut of that name any more.
        let library = AppleShortcuts(lister: { ["Other"] }, runsInBackground: false)
        executor.appleShortcuts = library
        let name = "Gone \(UUID().uuidString)"

        _ = executor.execute(action: .openTarget(payload: .shortcut(named: name)), phase: .down)
        waitFor { ToastManager.shared.testingToasts.contains { $0.message.contains(name) } }
        XCTAssertEqual(recorded.allLaunches.map(\.arguments), [["run", "--", name]])
        XCTAssertEqual(library.names, ["Other"], "asked again which shortcuts there are")
        XCTAssertEqual(ToastManager.shared.testingToasts.last?.message, "Shortcut “\(name)” can't be found in the Shortcuts app.")

        // One that is there and fails says so.
        let there = "There \(UUID().uuidString)"
        executor.appleShortcuts = AppleShortcuts(lister: { [there] }, runsInBackground: false)
        _ = executor.execute(action: .openTarget(payload: .shortcut(named: there)), phase: .down)
        waitFor { ToastManager.shared.testingToasts.contains { $0.message.contains(there) } }
        XCTAssertEqual(ToastManager.shared.testingToasts.last?.message, "Shortcut “\(there)” ended with an error.")

        // Nothing on the up of the press.
        _ = executor.execute(action: .openTarget(payload: .shortcut(named: there)), phase: .up)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(recorded.allLaunches.count, 2)
    }

    func testAPressOpensTheAddressAndSaysWhenNoAppOpensIt() throws {
        let executor = ShortcutExecutor()
        executor.opensTargets = true
        let recorded = Recorded()
        var outcome: ShortcutExecutor.AddressOpening = .opened
        executor.addressOpener = { address, done in
            recorded.add(address)
            done(outcome)
        }
        _ = executor.execute(action: .openTarget(payload: .address(url("https://example.com/docs"))), phase: .down)
        waitFor { !recorded.allAddresses.isEmpty }
        XCTAssertEqual(recorded.allAddresses, [url("https://example.com/docs")])

        outcome = .noApp
        let scheme = "nothing\(Int.random(in: 1000...9999))"
        _ = executor.execute(action: .openTarget(payload: .address(url(scheme + "://x"))), phase: .down)
        waitFor { ToastManager.shared.testingToasts.contains { $0.message.contains(scheme) } }
        XCTAssertEqual(ToastManager.shared.testingToasts.last?.message, "No app on this Mac opens “\(scheme)://x”.")
    }

    /// Everything a press opens or runs went through one queue: one that was stuck (a file
    /// on a volume that no longer answers) held up every other. It holds up only its own
    /// next press, which still comes after it.
    func testOneThatIsStuckHoldsUpOnlyItself() {
        let executor = ShortcutExecutor()
        executor.opensTargets = true
        let recorded = Recorded()
        let answers = DispatchSemaphore(value: 0)
        let stuck = url("https://stuck.example/\(UUID().uuidString)")
        let other = url("https://other.example/\(UUID().uuidString)")
        executor.addressOpener = { address, done in
            recorded.add(address)
            if address == stuck { answers.wait() }
            done(.opened)
        }
        executor.scriptLauncher = { launch, _ in recorded.add(launch) }
        defer { answers.signal(); answers.signal() }

        _ = executor.execute(action: .openTarget(payload: .address(stuck)), phase: .down)
        waitFor { recorded.allAddresses == [stuck] }
        _ = executor.execute(action: .openTarget(payload: .address(stuck)), phase: .down)
        _ = executor.execute(action: .openTarget(payload: .address(other)), phase: .down)
        _ = executor.execute(action: .openTarget(payload: .shortcut(named: "Make GIF")), phase: .down)
        waitFor { recorded.allAddresses.contains(other) && !recorded.allLaunches.isEmpty }
        XCTAssertEqual(recorded.allAddresses, [stuck, other], "the second press of the stuck one waits for the first")
        XCTAssertEqual(recorded.allLaunches.count, 1)

        answers.signal()
        waitFor { recorded.allAddresses.count == 3 }
        XCTAssertEqual(recorded.allAddresses, [stuck, other, stuck])
    }
}

// MARK: - The sheet before an import

final class OpenAddressAndShortcutSettingsFileTests: XCTestCase {

    private static let file = #"{"format":"scrollio-settings","formatVersion":1,"settings":{"buttonBindings":["#
        + #"{"createdAt":700000001,"id":"0B9C2C9E-6C51-4A57-9C2E-8E2B1E4C1A12","isEnabled":true,"#
        + #""openTarget":{"arguments":"","kind":"url","path":"https:\/\/example.com\/a\u00a0b"},"#
        + #""systemShortcutName":"openTarget","triggerEvent":{"code":5,"modifiers":0,"type":"mouse"}}"#
        + #"],"shortcutRingSettings":{"places":[{"action":"openTarget","openTarget":{"arguments":"","kind":"shortcut","path":"Make GIF"}}]}}}"#

    /// A stored address with a no-break space cannot be read: the sheet never shows a
    /// blank that is not one. The one below is percent-encoded, as typing it gives.
    func testTheSheetListsTheAddressAndTheShortcutBeforeTheImport() throws {
        XCTAssertEqual(try SettingsFile.read(Data(Self.file.utf8)).get().launchActions.count, 1, "the address with a no-break space is left out")

        let text = Self.file.replacingOccurrences(of: #"a\u00a0b"#, with: "docs")
        let contents = try SettingsFile.read(Data(text.utf8)).get()
        let launches = contents.launchActions
        XCTAssertEqual(launches.map(\.target), [.address(url("https://example.com/docs")), .shortcut(named: "Make GIF")])
        XCTAssertTrue(contents.bringsActions)
        XCTAssertEqual(
            SettingsFileText.launchLine(for: launches[0]),
            "\(ButtonTriggerNaming.title(for: launches[0].trigger)): opens the address https://example.com/docs"
        )
        XCTAssertEqual(SettingsFileText.launchLine(for: launches[1]), "Shortcut Ring, Top: runs the shortcut Make GIF")
        XCTAssertEqual(SettingsFileText.launchTitle(of: launches),
                       "2 actions open an app, a file or an address, or run a script or a shortcut")
        XCTAssertEqual(SettingsFileText.launchTitle(of: [launches[1]]),
                       "1 action opens an app, a file or an address, or runs a script or a shortcut")
        let script = SettingsFile.LaunchAction(
            trigger: launches[0].trigger, target: OpenTargetPayload(path: "/x.sh", bundleID: nil, arguments: "", kind: .script),
            applicationPath: nil
        )
        XCTAssertEqual(SettingsFileText.launchTitle(of: [script]), "1 action opens an app or a file, or runs a script", "as before")

        // Named in the list of every action as Buttons names them.
        let bindings = try XCTUnwrap(contents.bindings)
        XCTAssertEqual(SettingsFileText.actionName(of: bindings[0]), "Open Web Address: example.com/docs")
        XCTAssertEqual(SettingsFileText.actionName(of: ButtonBinding(triggerEvent: trigger(), openTarget: .shortcut(named: "Make GIF"))),
                       "Run Shortcut: Make GIF")

        // The sheet shows the box with both.
        let sheet = SettingsImportSheetViewController(content: .confirm(contents, fileName: "f.json"))
        _ = sheet.view
        XCTAssertEqual(sheet.launchTitleLabel?.stringValue, "2 actions open an app, a file or an address, or run a script or a shortcut")
        let lines = (sheet.launchList?.string ?? "").components(separatedBy: "\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[0].hasSuffix("opens the address https://example.com/docs"), lines[0])
        XCTAssertEqual(lines[1], "Shortcut Ring, Top: runs the shortcut Make GIF")
    }

    /// A name with a blank that is not one is shown as the sheet shows such blanks.
    func testAShortcutsNameIsShownWithItsInvisibleCharactersMadeVisible() {
        let action = SettingsFile.LaunchAction(
            trigger: trigger(), target: .shortcut(named: "Make\u{00a0}GIF"), applicationPath: nil, ringPlace: 0
        )
        let line = SettingsFileText.launchLine(for: action)
        XCTAssertFalse(line.contains("\u{00a0}"), line)
        XCTAssertTrue(line.hasPrefix("Shortcut Ring, Top: runs the shortcut Make"), line)
    }
}

// MARK: - The panes store what is chosen

final class OpenAddressAndShortcutPaneTests: XCTestCase {

    private var snapshot: OptionsSnapshot!

    override func setUp() {
        super.setUp()
        snapshot = OptionsSnapshot()
        Options.shared.buttons.binding = []
        Options.shared.ring = .default
        // A list of apps of the test's own: the snapshot keeps the list it found, not
        // its entries, so an app added to that list would stay after the test.
        Options.shared.application.applications = EnhanceArray<Application>(
            withArray: [], matchKey: "path", forObserver: { Options.shared.markChanged(.application) }
        )
        ButtonUtils.shared.invalidateCache()
    }

    override func tearDown() {
        snapshot.restore()
        snapshot = nil
        ShortcutRingController.forgetPreparedFaces()
        ButtonUtils.shared.invalidateCache()
        super.tearDown()
    }

    private static let key = ButtonBinding(
        triggerEvent: RecordedEvent(type: .keyboard, code: 96, modifiers: 524_288, deviceFilter: nil),
        systemShortcutName: "copy", isEnabled: true
    )

    /// "Run Shortcut" › "Make GIF" in the pull-down, with a list of its own.
    private func chooseShortcut(in pullDown: ButtonActionPullDown) throws {
        let run = try XCTUnwrap(pullDown.runShortcutMenu)
        run.library = AppleShortcuts(lister: { ["Make GIF"] }, runsInBackground: false)
        run.menuNeedsUpdate(run)
        pullDown.shortcutSelected(try XCTUnwrap(run.items.first))
    }

    /// "Open Web Address…", `text` typed, Done.
    private func chooseAddress(_ text: String, in pullDown: ButtonActionPullDown) throws {
        var shown: WebAddressPopover?
        pullDown.presentWebAddress = { popover, _, _ in shown = popover }
        let item = try XCTUnwrap(pullDown.menu?.items.first { $0.representedObject as? String == ShortcutManager.MenuMarker.openAddress })
        pullDown.shortcutSelected(item)
        let popover = try XCTUnwrap(shown)
        popover.makeContent(existing: nil)
        popover.textDidChange(to: text)
        popover.doneChosen()
    }

    func testButtonsStoresAShortcutAndAnAddressAndUndoBringsTheOneBefore() throws {
        Options.shared.buttons.binding = [Self.key]
        let pane = PreferencesButtonsViewController()
        let undo = UndoManager()
        undo.groupsByEvent = false
        pane.paneUndoManager = undo
        _ = pane.view

        undo.beginUndoGrouping()
        try chooseShortcut(in: try XCTUnwrap(pane.row(for: Self.key.id)).pullDown)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.openTarget), [.shortcut(named: "Make GIF")])
        XCTAssertEqual(Options.shared.buttons.binding.first?.id, Self.key.id, "the same row")

        undo.beginUndoGrouping()
        try chooseAddress("example.com", in: try XCTUnwrap(pane.row(for: Self.key.id)).pullDown)
        undo.endUndoGrouping()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.openTarget), [.address(url("https://example.com"))])

        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.openTarget), [.shortcut(named: "Make GIF")])
        undo.undo()
        XCTAssertEqual(Options.shared.buttons.binding.map(\.systemShortcutName), ["copy"])
    }

    func testAnAppsButtonsStoreAShortcutAndAnAddressForThatAppOnly() throws {
        let application = Application(path: "/System/Applications/Calculator.app")
        Options.shared.application.applications.append(application)
        application.setOwnButtonBindings([Self.key])
        let part = ApplicationButtonsViewController(application: application)
        _ = part.view

        try chooseShortcut(in: try XCTUnwrap(part.row(for: Self.key.id)).pullDown)
        XCTAssertEqual(application.ownButtonBindings.map(\.openTarget), [.shortcut(named: "Make GIF")])
        try chooseAddress("mailto:a@example.com", in: try XCTUnwrap(part.row(for: Self.key.id)).pullDown)
        XCTAssertEqual(application.ownButtonBindings.map(\.openTarget), [.address(url("mailto:a@example.com"))])
        XCTAssertTrue(Options.shared.buttons.binding.isEmpty, "Buttons stays as it was")
    }

    func testAPlaceOfTheRingStoresAShortcutAndAnAddress() throws {
        let controller = RingPreferencesViewController()
        controller.bindingSummary = { ShortcutRingBindingSummary(triggerTitles: []) }
        _ = controller.view

        try chooseShortcut(in: controller.pullDown(ofPlace: 2))
        XCTAssertEqual(Options.shared.ring[2].openTarget, .shortcut(named: "Make GIF"))
        // The address has a field of its own beside the ring, and Return or "Done" stores it;
        // what is no address is said and not stored, and the fields stay.
        let pullDown = controller.pullDown(ofPlace: 5)
        pullDown.shortcutSelected(try XCTUnwrap(pullDown.menu?.items.first {
            $0.representedObject as? String == ShortcutManager.MenuMarker.openAddress
        }))
        XCTAssertEqual(controller.editor.fields, .address)
        let type = { (text: String) in
            controller.editor.addressField.stringValue = text
            controller.editor.controlTextDidChange(
                Notification(name: NSControl.textDidChangeNotification, object: controller.editor.addressField)
            )
        }
        type("not an address")
        controller.editor.doneButton.performClick(nil)
        XCTAssertFalse(controller.editor.addressNote.isHidden)
        XCTAssertEqual(controller.editedPlace, 5)
        XCTAssertEqual(Options.shared.ring[5], ShortcutRingSettings.default[5])
        type("obsidian://open?vault=Notes")
        controller.editor.doneButton.performClick(nil)
        XCTAssertNil(controller.editedPlace)
        XCTAssertEqual(Options.shared.ring[5].openTarget, .address(url("obsidian://open?vault=Notes")))
        XCTAssertEqual(Options.shared.ring[0], ShortcutRingSettings.default[0], "the other places stay")
    }
}

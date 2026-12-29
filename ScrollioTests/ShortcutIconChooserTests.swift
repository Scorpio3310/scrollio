//
//  ShortcutIconChooserTests.swift
//  ScrollioTests
//
//  The icons under a recorded key combination's name (`ShortcutIconChooserView`): what a
//  search finds, among the chosen ones and the other SF Symbols, one typed character, "No
//  Icon", a picture of the user's own, the grid, and the plain list of names
//  (`SymbolNames.txt`), which must hold nothing that Apple restricts.
//

import XCTest
@testable import Scrollio_Debug

final class ShortcutIconChooserTests: XCTestCase {

    private func chooser(_ icon: ShortcutLabel.Icon?, width: CGFloat = 272) -> ShortcutIconChooserView {
        let chooser = ShortcutIconChooserView(icon: icon)
        chooser.setFrameSize(NSSize(width: width, height: ShortcutIconChooserLayout.searchHeight + ShortcutIconChooserLayout.popoverGridHeight))
        chooser.layoutSubtreeIfNeeded()
        return chooser
    }

    private func names(_ choices: ShortcutIconChoices) -> [String] {
        return choices.sections.flatMap { $0.entries }.map { entry in
            switch entry {
            case .noIcon: return "none"
            case .picture: return "picture"
            case .character(let text): return "“\(text)”"
            case .ownCharacter(let text): return text
            case .symbol(let symbol): return symbol.name
            }
        }
    }

    /// Without a search: "No Icon", then every chosen symbol in its group. A search shows
    /// what it finds of them, then the other SF Symbols by the words of their names.
    func testTheSearchFindsTheChosenIconsAndThenTheOthers() throws {
        let chooser = chooser(nil)
        XCTAssertEqual(names(chooser.choices), ["none"] + ShortcutIconSet.all.map { $0.name })
        XCTAssertEqual(chooser.choices.sections.map { $0.title }, ShortcutIconSet.groups.map { $0.title })
        XCTAssertEqual(chooser.grid.selectionIndexPaths, [IndexPath(item: 0, section: 0)], "No Icon is what there is")

        chooser.search("reload")
        XCTAssertEqual(names(chooser.choices), ["arrow.clockwise"])
        XCTAssertEqual(chooser.grid.marked, IndexPath(item: 0, section: 0), "the first result is ready for Return")
        XCTAssertEqual(chooser.grid.selectionIndexPaths, [], "and not chosen yet")
        for (query, first) in [("lasso", "lasso"), ("mirror", "arrow.left.and.right.righttriangle.left.righttriangle.right"),
                               ("keyframe", "diamond"), ("layers", "square.3.layers.3d"), ("fx", "f.cursive")] {
            chooser.search(query)
            XCTAssertEqual(names(chooser.choices).first, first, query)
        }
        chooser.search("hare")
        XCTAssertEqual(chooser.choices.sections.map { $0.title }, ["More Icons"], "only among the others")
        XCTAssertEqual(names(chooser.choices).first, "hare")
        chooser.search("folder")
        XCTAssertEqual(chooser.choices.sections.last?.title, "More Icons")
        XCTAssertEqual(Set(names(chooser.choices)).count, names(chooser.choices).count, "nothing twice")

        chooser.search("zzzq")
        XCTAssertTrue(chooser.choices.isEmpty)
        XCTAssertTrue(chooser.scrollView.isHidden)
        XCTAssertFalse(chooser.noMatchView.isHidden)
        chooser.search("")
        XCTAssertTrue(chooser.noMatchView.isHidden)
        XCTAssertEqual(names(chooser.choices).count, ShortcutIconSet.all.count + 1)
    }

    /// One character that can be seen (typed, pasted, or from the Emoji & Symbols viewer)
    /// is offered first, as a row of its own; an emoji or a sign finds no symbol.
    func testASingleTypedCharacterIsOfferedFirst() throws {
        let emoji = ShortcutIconChoices.matching("🔄")
        XCTAssertEqual(names(emoji), ["“🔄”"])
        XCTAssertNil(emoji.sections.first?.title, "no group's name over it")
        let letter = ShortcutIconChoices.matching(" R ")
        XCTAssertEqual(letter.first, .character("R"))
        XCTAssertTrue(names(letter).contains("arrow.clockwise"), "then the symbols the letter begins: reload")
        XCTAssertEqual(names(ShortcutIconChoices.matching("👨‍👩‍👧")), ["“👨‍👩‍👧”"], "one character of several scalars")
        XCTAssertNil(ShortcutIconChoices.matching("ab").indexPath(of: .character("a")), "two characters are a search")
        XCTAssertTrue(ShortcutIconChoices.matching("\u{200E}").isEmpty, "nothing that can be seen")
        XCTAssertEqual(String(format: NSLocalizedString("key-recorder-icon-use-character", comment: ""), "🔄"), "Use “🔄”")
    }

    /// A choice is told at once and stays the selected one; the icons stay where they are.
    /// Dimmed (while keys are recorded) they take nothing.
    func testAChoiceIsToldAtOnceAndTheIconsStay() throws {
        let chooser = chooser(.symbol("star"))
        var chosen: [ShortcutLabel.Icon?] = []
        chooser.onChoose = { chosen.append($0) }
        chooser.search("lasso")
        chooser.chooseMarked()
        XCTAssertEqual(chosen, [.symbol("lasso")])
        XCTAssertEqual(chooser.icon, .symbol("lasso"))
        chooser.search("")
        XCTAssertEqual(chooser.grid.selectionIndexPaths, [try XCTUnwrap(chooser.choices.indexPath(of: .symbol("lasso")))])
        chooser.choose(at: IndexPath(item: 0, section: 0))
        XCTAssertEqual(chosen, [.symbol("lasso"), nil], "No Icon")

        chooser.isEnabled = false
        chooser.choose(at: IndexPath(item: 3, section: 0))
        XCTAssertEqual(chosen.count, 2)
        XCTAssertNil(chooser.hitTest(NSPoint(x: 40, y: 40)))
    }

    /// "Your Picture…": the chosen file's small copy is the icon, first in the list after "No
    /// Icon"; a file that is no picture is said so and changes nothing.
    func testAPictureOfOnesOwn() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("chooser-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let good = folder.appendingPathComponent("logo.png"), bad = folder.appendingPathComponent("broken.png")
        try ShortcutPictureTests.png(wide: 200, high: 100).write(to: good)
        try Data("no picture".utf8).write(to: bad)

        let chooser = chooser(nil)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(chooser)
        defer { window.close() }
        var chosen: [ShortcutLabel.Icon?] = []
        chooser.onChoose = { chosen.append($0) }
        var panels: [Bool] = []
        chooser.onPanel = { panels.append($0) }
        var answers: [URL?] = [bad, nil, good]
        chooser.chooseFile = { _, done in done(answers.removeFirst()) }
        // (The file is read in the background: each time the test waits for what came of it.)
        var made: XCTestExpectation?
        chooser.makePicture = { url, done in
            ShortcutPictureMaker.make(contentsOf: url) { picture in
                XCTAssertTrue(Thread.isMainThread)
                done(picture)
                made?.fulfill()
            }
        }

        made = expectation(description: "read")
        chooser.pictureButton.performClick(nil)
        XCTAssertTrue(chooser.messageLabel.isHidden, "not on this thread")
        waitForExpectations(timeout: 20)
        XCTAssertTrue(chosen.isEmpty)
        XCTAssertEqual(chooser.messageLabel.stringValue, "This file can’t be used as a picture.")
        XCTAssertFalse(chooser.messageLabel.isHidden)
        chooser.pictureButton.performClick(nil)
        XCTAssertTrue(chosen.isEmpty, "Cancel")
        made = expectation(description: "read")
        chooser.pictureButton.performClick(nil)
        waitForExpectations(timeout: 20)
        // One that is too large is told apart.
        let before = chosen
        chooser.makePicture = { _, done in done(.tooLarge) }
        chooser.take(good)
        XCTAssertEqual(chooser.messageLabel.stringValue, "This picture is too large.")
        XCTAssertFalse(chooser.messageLabel.isHidden)
        XCTAssertEqual(chosen, before)
        chooser.say(nil)
        guard case .picture(let picture)?? = chosen.first else { return XCTFail("no picture") }
        XCTAssertEqual(ShortcutPictureMaker.image(of: picture)?.size, NSSize(width: 48, height: 24))
        XCTAssertEqual(panels, [true, false, true, false, true, false])
        XCTAssertTrue(chooser.messageLabel.isHidden)
        XCTAssertEqual(Array(names(chooser.choices).prefix(2)), ["none", "picture"])
        XCTAssertEqual(chooser.grid.selectionIndexPaths, [IndexPath(item: 1, section: 0)])
        // Another icon: the picture is not among them any more once they are shown anew.
        chooser.show(.symbol("star"))
        XCTAssertFalse(names(chooser.choices).contains("picture"))
        // Nothing opens in a test that does not ask for it.
        ShortcutIconChooserView().chooseYourPicture(nil)
    }

    /// A file is read in the background. What it holds comes too late once another icon was
    /// chosen, another shortcut stands in the fields, keys are recorded or the fields are done
    /// with: it is not taken, and nothing is said about it.
    func testAPictureThatComesTooLateIsDropped() throws {
        let chooser = chooser(.symbol("star"))
        var chosen: [ShortcutLabel.Icon?] = []
        chooser.onChoose = { chosen.append($0) }
        var answers: [(ShortcutPictureMaker.Outcome) -> Void] = []
        chooser.makePicture = { _, done in answers.append(done) }
        let file = URL(fileURLWithPath: "/nowhere/logo.png")
        let picture = try XCTUnwrap(ShortcutPictureTests.picture())
        let events: [(String, () -> Void)] = [
            ("another icon", { chooser.choose(at: IndexPath(item: 0, section: 0)) }),
            ("another shortcut", { chooser.show(.symbol("star")) }),
            ("a recording", { chooser.isEnabled = false; chooser.isEnabled = true }),
            ("the end", { chooser.forgetFile() }),
            ("another file", { chooser.take(file) }),
        ]
        for (name, event) in events {
            for result in [.picture(picture), .unusable, .tooLarge] as [ShortcutPictureMaker.Outcome] {
                chooser.take(file)
                let late = try XCTUnwrap(answers.last)
                event()
                chosen = []
                late(result)
                XCTAssertTrue(chosen.isEmpty, name)
                XCTAssertTrue(chooser.messageLabel.isHidden, name)
            }
        }
        answers.last?(.picture(picture))
        XCTAssertEqual(chosen, [.picture(picture)], "the last file is the one")
        // The open panel was up when the fields ended.
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(chooser)
        defer { window.close() }
        let asked = answers.count
        chooser.chooseFile = { _, done in chooser.forgetFile(); done(file) }
        chooser.chooseYourPicture(nil)
        XCTAssertEqual(answers.count, asked)
    }

    /// Return with nothing typed chooses nothing: the icon stays, also one that is not among
    /// the symbols. With something typed it is the first that was found.
    func testReturnWithNothingChosenKeepsTheIcon() throws {
        let icons: [ShortcutLabel.Icon?] = [.character("🔄"), .symbol("tortoise"), .symbol("not.a.symbol"), nil]
        for icon in icons {
            let chooser = chooser(icon)
            chooser.onChoose = { XCTAssertEqual($0, icon, "nothing else is chosen") }
            XCTAssertTrue(chooser.control(chooser.searchField, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:))))
            XCTAssertEqual(chooser.icon, icon, "the icon stays")
            XCTAssertNil(chooser.grid.selectionIndexPaths.first.flatMap { chooser.choices.entry(at: $0) }.flatMap { $0.icon == icon ? nil : $0 })
        }
        let chooser = chooser(.character("🔄"))
        chooser.searchField.stringValue = "hammer"
        chooser.controlTextDidChange(Notification(name: NSControl.textDidChangeNotification, object: chooser.searchField))
        XCTAssertTrue(chooser.control(chooser.searchField, textView: NSTextView(), doCommandBy: #selector(NSResponder.insertNewline(_:))))
        XCTAssertEqual(chooser.icon, .symbol("hammer"))
    }

    /// The way to an emoji: the field says that it takes a character, wherever it stands, and
    /// the button beside it opens the viewer of macOS, which types into the field.
    func testTheWayToAnEmojiIsInSight() throws {
        for width: CGFloat in [242, 272] {
            let chooser = chooser(nil, width: width)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
            window.isReleasedWhenClosed = false
            window.contentView?.addSubview(chooser)
            defer { window.close() }
            chooser.widthAnchor.constraint(equalToConstant: width).isActive = true
            chooser.heightAnchor.constraint(equalToConstant: 157).isActive = true
            window.contentView?.layoutSubtreeIfNeeded()
            let field = chooser.searchField
            let text = try XCTUnwrap(field.placeholderString)
            let cell = try XCTUnwrap(field.cell as? NSSearchFieldCell)
            let room = cell.searchTextRect(forBounds: field.bounds).width
            let needed = NSAttributedString(string: text, attributes: [.font: try XCTUnwrap(field.font)]).size().width
            XCTAssertLessThanOrEqual(ceil(needed), room, "\(text): \(needed) of \(room), \(width) wide")
            var opened = 0
            chooser.openCharacterPalette = {
                opened += 1
                XCTAssertNotNil(chooser.searchField.currentEditor(), "it types into the field")
            }
            chooser.emojiButton.performClick(nil)
            XCTAssertEqual(opened, 1)
            XCTAssertEqual(chooser.emojiButton.toolTip, NSLocalizedString("key-recorder-icon-emoji", comment: ""))
            XCTAssertEqual(chooser.pictureButton.accessibilityLabel(), NSLocalizedString("key-recorder-icon-your-picture", comment: ""))
        }
    }

    /// The arrows move a mark, not the choice: the icon stays the filled one until Return or
    /// Space takes what is marked, and Esc leaves it.
    func testTheArrowsMarkAndDoNotChoose() throws {
        let chooser = chooser(.symbol("star"))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView?.addSubview(chooser)
        defer { window.close() }
        chooser.widthAnchor.constraint(equalToConstant: 272).isActive = true
        chooser.heightAnchor.constraint(equalToConstant: 157).isActive = true
        window.contentView?.layoutSubtreeIfNeeded()
        var chosen: [ShortcutLabel.Icon?] = []
        var cancels = 0
        chooser.onChoose = { chosen.append($0) }
        chooser.onCancel = { cancels += 1 }
        let grid = chooser.grid
        func press(_ code: UInt16) throws {
            grid.keyDown(with: try XCTUnwrap(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code
            )))
        }
        let star = try XCTUnwrap(chooser.choices.indexPath(of: .symbol("star")))
        XCTAssertNil(grid.marked)
        XCTAssertTrue(window.makeFirstResponder(grid))
        XCTAssertEqual(grid.marked, star, "the keyboard comes in at the icon")
        try press(124)
        let next = IndexPath(item: star.item + 1, section: star.section)
        XCTAssertEqual(grid.marked, next)
        XCTAssertEqual(grid.selectionIndexPaths, [star])
        try press(125)
        XCTAssertEqual(grid.marked?.section, 1, "under Common comes the next group")
        try press(126)
        XCTAssertEqual(grid.marked?.section, 0)
        XCTAssertEqual(chooser.icon, .symbol("star"))
        try press(53)
        XCTAssertEqual(cancels, 1)
        XCTAssertTrue(chosen.isEmpty, "nothing was chosen on the way")
        XCTAssertEqual(grid.selectionIndexPaths, [star])
        let marked = try XCTUnwrap(grid.marked)
        try press(36)
        XCTAssertEqual(chosen, [try XCTUnwrap(chooser.choices.entry(at: marked)).icon])
        XCTAssertEqual(grid.selectionIndexPaths, [marked])
        XCTAssertTrue(window.makeFirstResponder(chooser.pictureButton) || window.makeFirstResponder(nil))
        XCTAssertNil(grid.marked, "the mark goes with the keyboard")
        // The two look different, also in one cell.
        let cell = ShortcutIconChooserCell(frame: NSRect(x: 0, y: 0, width: 29, height: 29))
        cell.entry = .symbol(ShortcutIconSet.all[0])
        func picture(_ isSelected: Bool, _ isMarked: Bool) throws -> Data {
            cell.isSelected = isSelected
            cell.isMarked = isMarked
            let rep = try XCTUnwrap(cell.bitmapImageRepForCachingDisplay(in: cell.bounds))
            cell.cacheDisplay(in: cell.bounds, to: rep)
            return try XCTUnwrap(rep.tiffRepresentation)
        }
        XCTAssertEqual(Set([try picture(false, false), try picture(true, false), try picture(false, true), try picture(true, true)]).count, 4)
    }

    /// A character that is the icon stands in a cell of its own size, in the ink of the cell.
    func testTheIconsOwnCharacterStandsInACell() throws {
        let chooser = chooser(.character("R"))
        let flow = try XCTUnwrap(chooser.grid.collectionViewLayout as? NSCollectionViewFlowLayout)
        let cells = (0..<8).compactMap { flow.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))?.frame }
        XCTAssertEqual(Set(cells.map(\.minY)).count, 1, "eight in the first row")
        XCTAssertEqual(cells[1].width, cells[0].width, accuracy: 1)
        let cell = ShortcutIconChooserCell(frame: NSRect(x: 0, y: 0, width: 29, height: 29))
        cell.entry = .ownCharacter("R")
        XCTAssertNotNil(cell.subviews.compactMap { $0 as? NSImageView }.first?.image)
        XCTAssertEqual(cell.accessibilityLabel(), "R")
        chooser.search("R")
        XCTAssertEqual(chooser.choices.first, .character("R"), "typed again it is the row that is offered")
    }

    /// The first group ends on a full row whatever stands before it, and an icon that is none
    /// of the chosen ones, a picture, a character or one of "More Icons", stands right after "No Icon" and
    /// is the marked one. A label from before with a symbol that is not offered any more
    /// (Apple keeps "video" to FaceTime) shows it as before.
    func testTheIconOfTheMomentIsShownAndTheRowsAreFull() throws {
        let picture = try XCTUnwrap(ShortcutPictureTests.picture())
        XCTAssertTrue(ShortcutIconSet.more.contains { $0.name == "hare" })
        let icons: [(ShortcutLabel.Icon?, String?)] = [
            (nil, nil), (.symbol("gearshape"), nil), (.symbol("not.a.symbol"), nil), (.character("R"), "R"), (.character("🔄"), "🔄"),
            (.picture(picture), "picture"), (.symbol("hare"), "hare"), (.symbol("video"), "video"),
        ]
        for (icon, second) in icons {
            let chooser = chooser(icon)
            for section in chooser.choices.sections {
                XCTAssertEqual(section.entries.count % ShortcutIconChooserLayout.columns, 0, section.title ?? "")
            }
            XCTAssertEqual(names(chooser.choices).first, "none")
            XCTAssertEqual(names(chooser.choices)[1], second ?? "arrow.clockwise")
            if second != nil {
                XCTAssertEqual(chooser.grid.selectionIndexPaths, [IndexPath(item: 1, section: 0)], second ?? "")
            }
        }
        // Chosen under "More Icons", it is there when the place is opened again.
        let chooser = chooser(nil)
        chooser.search("hare")
        chooser.chooseMarked()
        chooser.show(chooser.icon)
        XCTAssertEqual(names(chooser.choices)[1], "hare")
        XCTAssertTrue(ShortcutRingFace.hasSymbol(named: "video.slash"))
        XCTAssertEqual(ShortcutIconSet.readableName(ofSymbol: "video.slash"), "video slash")
    }

    /// An icon is found by the name of the listed action that shows it, whatever language the
    /// app runs in, and by the English words of what the apps for design call it.
    func testTheSearchFindsAnIconByTheActionThatShowsIt() throws {
        func found(_ query: String) -> [String] { return names(ShortcutIconChoices.matching(query)) }
        let offered = Set(ShortcutIconSet.all.map(\.name) + ShortcutIconSet.more.map(\.name))
        var asked = 0
        for shortcut in SystemShortcut.allShortcuts.values where offered.contains(shortcut.symbolName) {
            XCTAssertTrue(found(shortcut.localizedName).contains(shortcut.symbolName), "\(shortcut.identifier): \(shortcut.localizedName)")
            asked += 1
        }
        XCTAssertGreaterThan(asked, 40)
        for (query, name) in [
            ("color picker", "eyedropper"), ("gradient", "circle.lefthalf.filled"), ("opacity", "circle.lefthalf.filled"),
            ("stamp", "bandage"), ("upload", "square.and.arrow.up"), ("bring to front", "square.stack.3d.up"),
            ("webcam", "web.camera"), ("camera off", "person.slash"),
            // What people call things, whatever Apple calls the symbol.
            ("calculator", "plus.forwardslash.minus"), ("coffee", "cup.and.saucer"), ("money", "banknote"),
            ("rocket", "airplane.departure"), ("smile", "face.smiling"), ("printer", "printer"), ("home", "house"),
            ("heart", "heart"), ("car", "car"), ("map", "map"), ("weather", "cloud.sun"), ("game", "gamecontroller"),
            ("book", "book"), ("food", "fork.knife"), ("shop", "cart"), ("dog", "pawprint"),
        ] {
            XCTAssertTrue(found(query).contains(name), query)
        }
    }

    /// The search in other languages than English: accents do not count, and a word of a
    /// language without spaces is found inside another.
    func testTheSearchFindsWordsOfEveryLanguage() {
        let symbol = ShortcutIconSet.Symbol(name: "arrow.right", words: "右矢印 Flèche Puščica")
        for query in ["矢印", "右", "fleche", "FLÈ", "puscica", "arrow r"] {
            XCTAssertTrue(symbol.matches(query), query)
        }
        for query in ["左", "leche", "row"] {
            XCTAssertFalse(symbol.matches(query), "\(query): only the beginning of a word counts")
        }
    }

    /// Every symbol of the set has a readable name of its own in the catalog, which
    /// VoiceOver reads and the tool tip shows, not its
    /// identifier (F38); a symbol outside the set is read by its words.
    func testEverySymbolIsReadByAName() throws {
        var names = Set<String>()
        for symbol in ShortcutIconSet.all {
            let key = ShortcutIconSet.readableNameKey(ofSymbol: symbol.name)
            XCTAssertNotEqual(NSLocalizedString(key, comment: ""), key, "\(symbol.name) has a name in the catalog")
            XCTAssertFalse(symbol.readableName.contains("."), symbol.name)
            names.insert(symbol.readableName)
        }
        XCTAssertEqual(names.count, ShortcutIconSet.all.count, "no two read the same")
        let code = try XCTUnwrap(ShortcutIconSet.all.first { $0.name == "chevron.left.forwardslash.chevron.right" })
        XCTAssertEqual(code.readableName, "Code")
        let cell = ShortcutIconChooserCell(frame: NSRect(x: 0, y: 0, width: 36, height: 36))
        cell.entry = .symbol(code)
        XCTAssertEqual(cell.accessibilityLabel(), "Code")
        XCTAssertEqual(cell.toolTip, "Code")
        XCTAssertEqual(ShortcutIconSet.readableName(ofSymbol: "car.side"), "car side", "outside the set")
        XCTAssertTrue(ShortcutIconSet.groups(matching: "glass").flatMap { $0.symbols }.contains { $0.name == "magnifyingglass" },
                      "found by its readable name too")
    }

    /// The chosen "Use “R”" row is the accent colour with its character and its title in
    /// the ink that can be read there: the character too, which is drawn, not tinted (F26).
    func testTheChosenTypedCharacterStandsInTheInkOfTheAccent() throws {
        let cell = ShortcutIconChooserCell(frame: NSRect(x: 0, y: 0, width: 200, height: 30))
        cell.appearance = NSAppearance(named: .aqua)
        cell.entry = .character("R")
        cell.isSelected = true
        var expected = NSColor.white
        cell.effectiveAppearance.performAsCurrentDrawingAppearance {
            expected = ShortcutRingArtwork.litInk(on: .controlAccentColor)
        }
        XCTAssertEqual(cell.ink, expected)
        let imageView = try XCTUnwrap(cell.subviews.compactMap { $0 as? NSImageView }.first)
        let image = try XCTUnwrap(imageView.image)
        let rep = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 44, pixelsHigh: 44, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
            isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            image.draw(in: NSRect(x: 0, y: 0, width: 44, height: 44))
        }
        NSGraphicsContext.restoreGraphicsState()
        var brightness: [CGFloat] = []
        for x in 0..<44 {
            for y in 0..<44 {
                guard let colour = rep.colorAt(x: x, y: y), colour.alphaComponent > 0.8 else { continue }
                brightness.append(colour.brightnessComponent)
            }
        }
        XCTAssertFalse(brightness.isEmpty)
        let mean = brightness.reduce(0, +) / CGFloat(brightness.count)
        let inkIsLight = (expected.usingColorSpace(.deviceRGB)?.brightnessComponent ?? 1) > 0.5
        if inkIsLight {
            XCTAssertGreaterThan(mean, 0.8, "a light character on the accent, not the near-black label colour")
        } else {
            XCTAssertLessThan(mean, 0.3)
        }
        cell.isSelected = false
        XCTAssertEqual(cell.ink, .labelColor)
    }

    /// Eight columns whatever the width, and the chosen symbol selected and in sight.
    func testTheGridShowsEightColumnsAndTheChosenSymbol() throws {
        for width: CGFloat in [160, 189, 272] {
            let chooser = chooser(.symbol("hammer"), width: width)
            let flow = try XCTUnwrap(chooser.grid.collectionViewLayout as? NSCollectionViewFlowLayout)
            let row = (0..<8).compactMap { flow.layoutAttributesForItem(at: IndexPath(item: $0, section: 0))?.frame }
            XCTAssertEqual(row.count, 8)
            XCTAssertEqual(Set(row.map { $0.minY }).count, 1, "eight in the first row, \(width) pt wide")
            let ninth = try XCTUnwrap(flow.layoutAttributesForItem(at: IndexPath(item: 8, section: 0))?.frame)
            XCTAssertGreaterThan(ninth.minY, row[0].minY, "the ninth starts the next row")
            let hammer = try XCTUnwrap(chooser.choices.indexPath(of: .symbol("hammer")))
            XCTAssertEqual(chooser.grid.selectionIndexPaths, [hammer])
            let frame = try XCTUnwrap(flow.layoutAttributesForItem(at: hammer)?.frame)
            XCTAssertTrue(chooser.scrollView.documentVisibleRect.contains(frame), "the chosen symbol is in view")
        }
    }

    // MARK: The list of names

    /// Every name of the list and of the chosen set is a symbol of this Mac, once, and none
    /// of them is one that Apple restricts to its own products and features, by the list in
    /// this Mac's own system; none needs a macOS newer than 14.0.
    func testNoListedSymbolIsRestrictedOrMissing() throws {
        let more = ShortcutIconSet.more.map(\.name)
        XCTAssertGreaterThan(more.count, 1_900)
        let all = more + ShortcutIconSet.all.map(\.name)
        XCTAssertEqual(Set(all).count, all.count)
        for name in all {
            XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
            XCTAssertEqual(ShortcutLabel.cleaned(.symbol(name)), .symbol(name), name)
        }
        for name in more {
            let parts = name.split(separator: ".")
            XCTAssertFalse(parts.contains("fill"), "\(name): a variant")
            XCTAssertFalse(parts.contains { ["ar", "he", "hi", "ja", "ko", "th", "zh", "rtl"].contains($0) }, "\(name): another script")
        }
        let resources = URL(fileURLWithPath: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources")
        guard let restricted = NSDictionary(contentsOf: resources.appendingPathComponent("symbol_restrictions.strings")) as? [String: String],
              let availability = NSDictionary(contentsOf: resources.appendingPathComponent("name_availability.plist")),
              let symbols = availability["symbols"] as? [String: String],
              let releases = availability["year_to_release"] as? [String: [String: String]] else {
            throw XCTSkip("This Mac has no list of restricted symbols where it is expected")
        }
        XCTAssertGreaterThan(restricted.count, 100)
        // One drawing under one name: an older name of a symbol that is in the list.
        let aliases = NSDictionary(contentsOf: resources.appendingPathComponent("name_aliases.strings")) as? [String: String] ?? [:]
        XCTAssertFalse(aliases.isEmpty)
        XCTAssertEqual(more.filter { aliases[$0].map(Set(all).contains) == true }, [], "the same drawing twice")
        // (Some are restricted only under the newest name of the drawing: "visionpro",
        // "applelogo".)
        let isRestricted: (String) -> Bool = { name in
            var name = name
            for _ in 0..<10 {
                if restricted[name] != nil { return true }
                guard let newer = aliases[name] else { return false }
                name = newer
            }
            return false
        }
        XCTAssertTrue(["applelogo", "visionpro", "homekit", "video"].allSatisfy(isRestricted), "the lists are read as they are meant")
        XCTAssertEqual(all.filter(isRestricted), [], "Apple restricts these to its own products")
        let newer = all.filter { name in
            guard let version = symbols[name].flatMap({ releases[$0]?["macOS"] }) else { return true }
            return version.compare("14.0", options: .numeric) == .orderedDescending
        }
        XCTAssertEqual(newer, [], "macOS 14.0 does not have these")
    }
}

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
        XCTAssertEqual(chooser.grid.selectionIndexPaths, [IndexPath(item: 0, section: 0)], "the first result is ready for Return")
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
        chooser.chooseSelected()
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

        chooser.pictureButton.performClick(nil)
        XCTAssertTrue(chosen.isEmpty)
        XCTAssertEqual(chooser.messageLabel.stringValue, "This file can’t be used as a picture.")
        XCTAssertFalse(chooser.messageLabel.isHidden)
        chooser.pictureButton.performClick(nil)
        XCTAssertTrue(chosen.isEmpty, "Cancel")
        chooser.pictureButton.performClick(nil)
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
        XCTAssertGreaterThan(more.count, 2_000)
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
        // (The two were among the chosen ones before there was a list.)
        XCTAssertEqual(
            Set(all.filter { restricted[$0] != nil }).subtracting(["video", "video.slash"]), [],
            "Apple restricts these to its own products"
        )
        XCTAssertEqual(more.filter { restricted[$0] != nil }, [])
        let newer = all.filter { name in
            guard let version = symbols[name].flatMap({ releases[$0]?["macOS"] }) else { return true }
            return version.compare("14.0", options: .numeric) == .orderedDescending
        }
        XCTAssertEqual(newer, [], "macOS 14.0 does not have these")
    }
}

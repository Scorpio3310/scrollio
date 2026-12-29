//
//  ShortcutIconChooser.swift
//  Scrollio
//
//  The icons for a recorded key combination, always in sight under its keys and its name:
//  beside a place of the Shortcut Ring in Settings, and in the popover of a button's or a
//  gesture's shortcut. A search field on top with "Your Picture…" beside it, and under them
//  a grid that scrolls: "No Icon" first, then the icon of the moment while it is none of the
//  chosen symbols (the user's own picture or character, one of the other symbols), then
//  these in their groups (`ShortcutIconSet`), always in full rows. The search also finds the
//  other SF Symbols by the words of their names, in a last group. When it holds one
//  character that can be seen (typed, pasted, or put there by the system's Emoji & Symbols
//  viewer), that character is offered first: "Use “🔄”".
//
//  "Your Picture…" chooses a file in an open panel, a sheet on the window; a file dropped on
//  the icons does the same. Only a small copy is kept (`ShortcutPictureMaker`), which is made
//  in the background: one that arrives when the icons show something else is not taken.
//
//  It keeps its size whatever it shows. A click, Return or Space chooses, at once; arrows
//  move in the grid. It stores nothing: it tells `onChoose` what was chosen (nil: no icon).
//

import Cocoa

/// The chooser's sizes, in points.
enum ShortcutIconChooserLayout {
    static let columns = 8
    static let spacing: CGFloat = 1
    static let headerHeight: CGFloat = 21
    static let inset: CGFloat = 5
    static let searchHeight: CGFloat = 29
    /// The space under a group, before the next group's name.
    static let groupGap: CGFloat = 3
    /// The visible part of the grid in a popover: the first group (two rows under its name)
    /// and the next one's name and row, cut: that says "it scrolls".
    static let popoverGridHeight: CGFloat = 128

    /// A square cell: eight of them, seven gaps and the insets fill `width`.
    static func cell(width: CGFloat) -> CGFloat {
        return max(16, floor((width - 2 * inset - CGFloat(columns - 1) * spacing) / CGFloat(columns)))
    }
}

/// What the chooser offers for a search: one typed character first, then the groups of
/// symbols the search finds. Pure.
struct ShortcutIconChoices: Equatable {

    enum Entry: Equatable {
        /// "No Icon", the first of the list.
        case noIcon
        /// The user's own picture, while it is the icon.
        case picture(ShortcutPicture)
        /// The character the user typed, while it is the icon.
        case ownCharacter(String)
        /// "Use “🔄”": the one character of the search.
        case character(String)
        case symbol(ShortcutIconSet.Symbol)

        var icon: ShortcutLabel.Icon? {
            switch self {
            case .noIcon:
                return nil
            case .picture(let picture):
                return .picture(picture)
            case .character(let text), .ownCharacter(let text):
                return .character(text)
            case .symbol(let symbol):
                return .symbol(symbol.name)
            }
        }
    }

    struct Section: Equatable {
        /// The group's name; nil for the typed character, which stands above the groups.
        let title: String?
        let entries: [Entry]
    }

    let sections: [Section]

    var isEmpty: Bool {
        return sections.isEmpty
    }

    var first: Entry? {
        return sections.first?.entries.first
    }

    func entry(at indexPath: IndexPath) -> Entry? {
        guard sections.indices.contains(indexPath.section),
              sections[indexPath.section].entries.indices.contains(indexPath.item) else { return nil }
        return sections[indexPath.section].entries[indexPath.item]
    }

    /// Where `icon` stands among the entries (nil: "No Icon"); nil: not there.
    func indexPath(of icon: ShortcutLabel.Icon?) -> IndexPath? {
        for (section, group) in sections.enumerated() {
            if let item = group.entries.firstIndex(where: { $0.icon == icon }) {
                return IndexPath(item: item, section: section)
            }
        }
        return nil
    }

    /// What `query` finds. Empty: "No Icon", `icon` itself while it is a picture, a character
    /// or a symbol that stands in no group, and every group; the first group ends on a full row (while
    /// `icon` stands before it, its last symbol makes room and is found by the search only).
    /// One character that can be seen: that character first. A query with no letter or digit
    /// in it (an emoji, a sign) finds no symbol: the search matches words.
    static func matching(_ query: String, icon: ShortcutLabel.Icon? = nil) -> ShortcutIconChoices {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var sections: [Section] = []
        if trimmed.count == 1, case .character(let typed)? = ShortcutLabel.cleaned(.character(trimmed)) {
            sections.append(Section(title: nil, entries: [.character(typed)]))
        }
        let hasWords = trimmed.isEmpty || trimmed.contains { $0.isLetter || $0.isNumber }
        if hasWords {
            sections += ShortcutIconSet.groups(matching: trimmed).map { group in
                Section(title: group.title, entries: group.symbols.map { .symbol($0) })
            }
            let more = ShortcutIconSet.more(matching: trimmed)
            if !more.isEmpty {
                sections.append(Section(
                    title: NSLocalizedString("key-recorder-icon-group-other", comment: ""), entries: more.map { .symbol($0) }
                ))
            }
        }
        if trimmed.isEmpty, let first = sections.first {
            var leading: [Entry] = [.noIcon]
            switch icon {
            case .picture(let picture)?:
                leading.append(.picture(picture))
            case .symbol(let name)? where !ShortcutIconSet.all.contains { $0.name == name } && ShortcutRingFace.hasSymbol(named: name):
                leading.append(.symbol(ShortcutIconSet.Symbol(name: name, words: "")))
            case .character(let text)?:
                leading.append(.ownCharacter(text))
            case .symbol?, nil:
                break
            }
            let entries = leading + first.entries
            let columns = ShortcutIconChooserLayout.columns
            sections[0] = Section(title: first.title, entries: Array(entries.prefix(entries.count / columns * columns)))
        }
        return ShortcutIconChoices(sections: sections)
    }
}

// MARK: - The grid's parts

/// A group's name over its symbols.
final class ShortcutIconChooserHeader: NSView, NSCollectionViewElement {

    static let identifier = NSUserInterfaceItemIdentifier("shortcut-icon-chooser-header")

    let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        label.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold)
        label.textColor = .secondaryLabelColor
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: ShortcutIconChooserLayout.inset + 2),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -ShortcutIconChooserLayout.inset),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutIconChooserHeader is built in code")
    }
}

/// One entry: a symbol, the user's picture or character or "No Icon" in a square cell, or the
/// typed character as a wide row ("🔄  Use “🔄”"). The chosen (selected) one is a solid accent rounded square with the
/// symbol, or the typed character, in white (near black on a light accent such as Yellow,
/// as the ring's lit places).
final class ShortcutIconChooserCell: NSView {

    private let imageView = NSImageView()
    private let title = NSTextField(labelWithString: "")
    var onPress: (() -> Void)?

    var entry: ShortcutIconChoices.Entry? {
        didSet { fill() }
    }

    var isSelected = false {
        didSet {
            guard isSelected != oldValue else { return }
            colour()
            needsDisplay = true
            setAccessibilitySelected(isSelected)
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        imageView.imageScaling = .scaleNone
        imageView.translatesAutoresizingMaskIntoConstraints = false
        title.translatesAutoresizingMaskIntoConstraints = false
        title.lineBreakMode = .byTruncatingTail
        addSubview(imageView)
        addSubview(title)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutIconChooserCell is built in code")
    }

    private var layout: [NSLayoutConstraint] = []

    private func fillSquare(_ image: NSImage?, name: String) {
        imageView.image = image
        title.isHidden = true
        layout = [
            imageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ]
        toolTip = name
        setAccessibilityLabel(name)
    }

    private static func symbol(_ name: String) -> NSImage? {
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 14, weight: .regular))
    }

    private func fill() {
        NSLayoutConstraint.deactivate(layout)
        switch entry {
        case .noIcon?:
            fillSquare(Self.symbol("circle.slash"), name: NSLocalizedString("key-recorder-icon-none", comment: ""))
        case .picture?:
            fillSquare(
                entry?.icon.flatMap { ShortcutIconSet.image(of: $0, side: 19) },
                name: NSLocalizedString("key-recorder-icon-name-your-picture", comment: "")
            )
        case .ownCharacter(let text)?:
            // (Drawn in the ink: `colour`.)
            fillSquare(nil, name: text)
        case .symbol(let symbol)?:
            fillSquare(Self.symbol(symbol.name), name: symbol.readableName)
        case .character(let text)?:
            imageView.image = ShortcutIconSet.image(of: .character(text), side: 20)
            let use = String(format: NSLocalizedString("key-recorder-icon-use-character", comment: ""), text)
            title.stringValue = use
            title.isHidden = false
            layout = [
                imageView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
                imageView.centerYAnchor.constraint(equalTo: centerYAnchor),
                imageView.widthAnchor.constraint(equalToConstant: 22),
                title.leadingAnchor.constraint(equalTo: imageView.trailingAnchor, constant: 8),
                title.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6),
                title.centerYAnchor.constraint(equalTo: centerYAnchor),
            ]
            toolTip = nil
            setAccessibilityLabel(use)
        case nil:
            imageView.image = nil
            title.isHidden = true
        }
        NSLayoutConstraint.activate(layout)
        colour()
    }

    /// What stands on the cell: the label colour, or while it is the chosen one what can be
    /// read on the accent colour of this appearance.
    var ink: NSColor {
        guard isSelected else { return .labelColor }
        var ink = NSColor.white
        effectiveAppearance.performAsCurrentDrawingAppearance {
            ink = ShortcutRingArtwork.litInk(on: .controlAccentColor)
        }
        return ink
    }

    private func colour() {
        let ink = self.ink
        imageView.contentTintColor = ink
        title.textColor = ink
        // A typed character is drawn, not tinted: it is drawn again in the ink.
        switch entry {
        case .character(let text)?:
            imageView.image = ShortcutIconSet.image(of: .character(text), side: 20, ink: ink)
        case .ownCharacter(let text)?:
            imageView.image = ShortcutIconSet.image(of: .character(text), side: 19, ink: ink)
        default:
            break
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        // (The accent colour, and the ink on it, follow the appearance.)
        colour()
    }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected else { return }
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    override func accessibilityPerformPress() -> Bool {
        onPress?()
        return onPress != nil
    }
}

final class ShortcutIconChooserItem: NSCollectionViewItem {

    static let identifier = NSUserInterfaceItemIdentifier("shortcut-icon-chooser-item")

    var cell: ShortcutIconChooserCell {
        return view as! ShortcutIconChooserCell
    }

    override func loadView() {
        view = ShortcutIconChooserCell(frame: NSRect(x: 0, y: 0, width: 29, height: 29))
    }

    override var isSelected: Bool {
        didSet { cell.isSelected = isSelected }
    }
}

/// The grid: a click on an entry chooses it, Return or Space chooses the selected one, Esc
/// closes, and the up arrow on the first row goes back to the search field.
final class ShortcutIconChooserGrid: NSCollectionView {

    var onChooseAt: ((IndexPath) -> Void)?
    var onCancel: (() -> Void)?
    var onLeaveTop: (() -> Void)?

    // The grid takes the keyboard also without "Keyboard navigation" on in System Settings.
    override var acceptsFirstResponder: Bool { return true }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        let point = convert(event.locationInWindow, from: nil)
        if let indexPath = indexPathForItem(at: point) {
            onChooseAt?(indexPath)
        }
    }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76, 49: // Return, Enter, Space
            if let indexPath = selectionIndexPaths.first {
                onChooseAt?(indexPath)
            }
        case 53: // Esc
            onCancel?()
        case 126 where isOnTheFirstRow(selectionIndexPaths.first):
            onLeaveTop?()
        default:
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    private func isOnTheFirstRow(_ indexPath: IndexPath?) -> Bool {
        guard let indexPath, let frame = collectionViewLayout?.layoutAttributesForItem(at: indexPath)?.frame,
              let top = collectionViewLayout?.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame else {
            return indexPath == nil
        }
        return abs(frame.minY - top.minY) < 1
    }
}

// MARK: - The chooser

final class ShortcutIconChooserView: NSView, NSCollectionViewDataSource, NSCollectionViewDelegateFlowLayout,
    NSSearchFieldDelegate {

    enum Identifier {
        static let search = NSUserInterfaceItemIdentifier("shortcut-label-icon-search")
        static let grid = NSUserInterfaceItemIdentifier("shortcut-label-icon-grid")
        static let noMatch = NSUserInterfaceItemIdentifier("shortcut-label-icon-no-match")
        static let picture = NSUserInterfaceItemIdentifier("shortcut-label-icon-picture")
    }

    /// The icon of the moment; nil: none.
    private(set) var icon: ShortcutLabel.Icon?
    /// What was chosen: an icon, or nil for "No Icon".
    var onChoose: ((ShortcutLabel.Icon?) -> Void)?
    /// Esc with nothing typed: whoever shows the icons may close. Nil: Esc goes on.
    var onCancel: (() -> Void)?
    /// "Your Picture…" opens and closes its panel: a popover around the icons must stay.
    var onPanel: ((_ isOpen: Bool) -> Void)?
    /// Makes the small copy of a chosen file, in the background. Tests replace it.
    var makePicture: (URL, @escaping (ShortcutPicture?) -> Void) -> Void = ShortcutPictureMaker.make
    /// Counts what makes a file that was asked for, or is still read, out of date: another
    /// icon, another shortcut in the fields, their end.
    private var fileTurn = 0

    /// Chooses a picture's file in an open panel, a sheet on the window. Nothing opens under
    /// XCTest.
    var chooseFile: (NSWindow, @escaping (URL?) -> Void) -> Void = ShortcutIconChooserView.openPanel

    let searchField = NSSearchField()
    let pictureButton = NSButton(title: "", target: nil, action: nil)
    let grid = ShortcutIconChooserGrid()
    let scrollView = NSScrollView()
    let noMatchView = NSStackView()
    /// A sentence over the dimmed icons (`say`).
    let messageLabel = NSTextField(wrappingLabelWithString: "")

    private(set) var choices = ShortcutIconChoices.matching("")
    /// Something is typed in the search.
    private var isSearching = false
    private var scrollsToSelectionOnLayout = true
    private var isDropTarget = false {
        didSet { needsDisplay = true }
    }

    /// Off: the icons are dimmed and take nothing (keys are being recorded).
    var isEnabled = true {
        didSet {
            guard isEnabled != oldValue else { return }
            forgetFile()
            searchField.isEnabled = isEnabled
            pictureButton.isEnabled = isEnabled
            showDimming()
        }
    }

    init(icon: ShortcutLabel.Icon? = nil) {
        super.init(frame: NSRect(x: 0, y: 0, width: 272, height: 157))
        translatesAutoresizingMaskIntoConstraints = false
        build()
        show(icon)
        ShortcutIconSet.prepareSearch()
    }

    required init?(coder: NSCoder) {
        fatalError("ShortcutIconChooserView is built in code")
    }

    private static func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    // MARK: Showing

    /// Shows `icon` as the one of the moment, in sight, with nothing typed in the search.
    func show(_ icon: ShortcutLabel.Icon?) {
        forgetFile()
        self.icon = icon
        searchField.stringValue = ""
        say(nil)
        search("")
    }

    /// Shows what `query` finds, the first entry selected when something was typed, the
    /// icon of the moment when nothing was.
    func search(_ query: String) {
        choices = ShortcutIconChoices.matching(query, icon: icon)
        grid.reloadData()
        let found = !choices.isEmpty
        scrollView.isHidden = !found
        noMatchView.isHidden = found
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        isSearching = !trimmed.isEmpty
        let selected = trimmed.isEmpty ? choices.indexPath(of: icon) : (found ? IndexPath(item: 0, section: 0) : nil)
        grid.selectionIndexPaths = selected.map { [$0] } ?? []
        if trimmed.isEmpty, selected != nil {
            scrollsToSelectionOnLayout = true
            needsLayout = true
        } else {
            scrollView.contentView.scroll(to: .zero)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
    }

    /// `text` over the icons, which are dimmed under it; nil: nothing, the icons as they are.
    func say(_ text: String?) {
        messageLabel.stringValue = text ?? ""
        messageLabel.isHidden = text == nil
        showDimming()
    }

    private func showDimming() {
        let hasMessage = !messageLabel.isHidden
        scrollView.alphaValue = hasMessage ? 0.12 : isEnabled ? 1 : 0.4
        noMatchView.alphaValue = hasMessage ? 0 : isEnabled ? 1 : 0.4
    }

    /// The selected entry is chosen; with none, the first one that was found (Return in
    /// the search field). With nothing typed and nothing selected (the icon is a symbol this
    /// Mac does not have) nothing was chosen, and the icon stays.
    func chooseSelected() {
        if let indexPath = grid.selectionIndexPaths.first {
            choose(at: indexPath)
        } else if isSearching, !choices.isEmpty {
            choose(at: IndexPath(item: 0, section: 0))
        }
    }

    /// The entry is the icon now, and stays the selected one; the grid does not move under
    /// the pointer.
    func choose(at indexPath: IndexPath) {
        guard isEnabled, let entry = choices.entry(at: indexPath) else { return }
        forgetFile()
        say(nil)
        icon = entry.icon
        if grid.selectionIndexPaths != [indexPath] {
            grid.selectionIndexPaths = [indexPath]
        }
        onChoose?(entry.icon)
    }

    // MARK: A picture of the user's own

    @objc func chooseYourPicture(_ sender: Any?) {
        // (From a popover: the window it belongs to.)
        guard isEnabled, let window = window?.parent ?? window else { return }
        onPanel?(true)
        let turn = fileTurn
        chooseFile(window) { [weak self] url in
            guard let self else { return }
            self.onPanel?(false)
            if let url, self.fileTurn == turn { self.take(url) }
        }
    }

    /// Whoever holds the icons is done with them: a file that is still read is not taken any
    /// more, and nothing is said about it.
    func forgetFile() {
        fileTurn += 1
    }

    private static func openPanel(_ window: NSWindow, _ done: @escaping (URL?) -> Void) {
        guard !AppRuntime.isRunningXCTest else { return done(nil) }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = ShortcutPictureMaker.contentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.beginSheetModal(for: window) { response in
            done(response == .OK ? panel.url : nil)
        }
    }

    /// The file's picture is the icon as soon as its small copy is made, unless something else
    /// came first (`forgetFile`); a file that has none is said so over the icons for a moment.
    func take(_ url: URL) {
        fileTurn += 1
        let turn = fileTurn
        makePicture(url) { [weak self] picture in
            guard let self, self.fileTurn == turn else { return }
            guard let picture else { return self.refuseFile() }
            self.show(.picture(picture))
            self.onChoose?(self.icon)
        }
    }

    private func refuseFile() {
        let refused = Self.text("key-recorder-icon-picture-refused")
        say(refused)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: refused, .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            guard let self, self.messageLabel.stringValue == refused else { return }
            self.say(nil)
        }
    }

    private func file(of sender: NSDraggingInfo) -> URL? {
        let found = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true])
        guard isEnabled, let url = (found as? [URL])?.first, ShortcutPictureMaker.takes(url) else { return nil }
        return url
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        isDropTarget = file(of: sender) != nil
        return isDropTarget ? .copy : []
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        return isDropTarget ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDropTarget = false
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDropTarget = false
        guard let url = file(of: sender) else { return false }
        take(url)
        return true
    }

    // MARK: The search field

    func controlTextDidChange(_ notification: Notification) {
        guard notification.object as? NSSearchField === searchField else { return }
        say(nil)
        search(searchField.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard control === searchField else { return false }
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            chooseSelected()
            return true
        case #selector(NSResponder.moveDown(_:)):
            guard !choices.isEmpty else { return true }
            if grid.selectionIndexPaths.isEmpty {
                grid.selectionIndexPaths = [IndexPath(item: 0, section: 0)]
            }
            window?.makeFirstResponder(grid)
            if let selected = grid.selectionIndexPaths.first {
                grid.scrollToItems(at: [selected], scrollPosition: .nearestHorizontalEdge)
            }
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            // What was typed goes first.
            if !searchField.stringValue.isEmpty {
                searchField.stringValue = ""
                search("")
                return true
            }
            guard let onCancel else { return false }
            onCancel()
            return true
        default:
            return false
        }
    }

    // MARK: The grid's data

    func numberOfSections(in collectionView: NSCollectionView) -> Int {
        return choices.sections.count
    }

    func collectionView(_ collectionView: NSCollectionView, numberOfItemsInSection section: Int) -> Int {
        return choices.sections[section].entries.count
    }

    func collectionView(_ collectionView: NSCollectionView, itemForRepresentedObjectAt indexPath: IndexPath) -> NSCollectionViewItem {
        let item = collectionView.makeItem(withIdentifier: ShortcutIconChooserItem.identifier, for: indexPath)
        if let item = item as? ShortcutIconChooserItem {
            item.cell.entry = choices.entry(at: indexPath)
            item.cell.isSelected = collectionView.selectionIndexPaths.contains(indexPath)
            item.cell.onPress = { [weak self] in self?.choose(at: indexPath) }
        }
        return item
    }

    func collectionView(_ collectionView: NSCollectionView, viewForSupplementaryElementOfKind kind: NSCollectionView.SupplementaryElementKind,
                        at indexPath: IndexPath) -> NSView {
        let header = collectionView.makeSupplementaryView(ofKind: kind, withIdentifier: ShortcutIconChooserHeader.identifier, for: indexPath)
        (header as? ShortcutIconChooserHeader)?.label.stringValue = choices.sections[indexPath.section].title ?? ""
        return header
    }

    private var gridWidth: CGFloat {
        return scrollView.contentSize.width > 0 ? scrollView.contentSize.width : bounds.width
    }

    func collectionView(_ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> NSSize {
        let side = ShortcutIconChooserLayout.cell(width: gridWidth)
        if case .character? = choices.entry(at: indexPath) {
            return NSSize(width: gridWidth - 2 * ShortcutIconChooserLayout.inset, height: side)
        }
        return NSSize(width: side, height: side)
    }

    func collectionView(_ collectionView: NSCollectionView, layout collectionViewLayout: NSCollectionViewLayout,
                        referenceSizeForHeaderInSection section: Int) -> NSSize {
        let titled = choices.sections[section].title != nil
        return NSSize(width: 0, height: titled ? ShortcutIconChooserLayout.headerHeight : 4)
    }

    // MARK: Building

    private func build() {
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(Self.text("key-recorder-icon"))
        registerForDraggedTypes([.fileURL])

        searchField.placeholderString = Self.text("key-recorder-icon-search-short")
        // (The field is short: the rest of what it takes is its tool tip.)
        searchField.toolTip = Self.text("key-recorder-icon-search")
        searchField.setAccessibilityLabel(Self.text("key-recorder-icon-search"))
        searchField.controlSize = .small
        searchField.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        searchField.delegate = self
        searchField.identifier = Identifier.search
        searchField.sendsSearchStringImmediately = true
        searchField.setContentHuggingPriority(.defaultLow, for: .horizontal)
        searchField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        pictureButton.title = Self.text("key-recorder-icon-your-picture")
        pictureButton.bezelStyle = .push
        pictureButton.controlSize = .small
        pictureButton.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        pictureButton.target = self
        pictureButton.action = #selector(chooseYourPicture(_:))
        pictureButton.identifier = Identifier.picture

        let layout = ShortcutIconChooserLayout.self
        let flow = NSCollectionViewFlowLayout()
        flow.minimumInteritemSpacing = layout.spacing
        flow.minimumLineSpacing = layout.spacing
        flow.sectionInset = NSEdgeInsets(top: 0, left: layout.inset, bottom: layout.groupGap, right: layout.inset)
        flow.headerReferenceSize = NSSize(width: 0, height: layout.headerHeight)
        grid.collectionViewLayout = flow
        grid.register(ShortcutIconChooserItem.self, forItemWithIdentifier: ShortcutIconChooserItem.identifier)
        grid.register(ShortcutIconChooserHeader.self, forSupplementaryViewOfKind: NSCollectionView.elementKindSectionHeader,
                      withIdentifier: ShortcutIconChooserHeader.identifier)
        grid.dataSource = self
        grid.delegate = self
        grid.isSelectable = true
        grid.allowsMultipleSelection = false
        grid.allowsEmptySelection = true
        grid.backgroundColors = [.clear]
        grid.identifier = Identifier.grid
        grid.setAccessibilityLabel(Self.text("key-recorder-icon"))
        grid.onChooseAt = { [weak self] indexPath in self?.choose(at: indexPath) }
        grid.onCancel = { [weak self] in self?.onCancel?() }
        grid.onLeaveTop = { [weak self] in
            guard let self else { return }
            self.window?.makeFirstResponder(self.searchField)
        }

        scrollView.documentView = grid
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        // (Over the grid, never beside it: a scroll bar beside it would take a column.)
        scrollView.scrollerStyle = .overlay

        let noMatch = NSTextField(labelWithString: Self.text("key-recorder-icon-no-match"))
        noMatch.font = NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        noMatch.textColor = .secondaryLabelColor
        let noMatchHint = NSTextField(wrappingLabelWithString: Self.text("key-recorder-icon-no-match-hint"))
        noMatchHint.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        noMatchHint.textColor = .secondaryLabelColor
        noMatchHint.alignment = .center
        noMatchHint.preferredMaxLayoutWidth = 200
        noMatchView.orientation = .vertical
        noMatchView.alignment = .centerX
        noMatchView.spacing = 4
        noMatchView.setViews([noMatch, noMatchHint], in: .center)
        noMatchView.identifier = Identifier.noMatch
        noMatchView.isHidden = true

        messageLabel.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        messageLabel.alignment = .center
        messageLabel.isSelectable = false
        messageLabel.isHidden = true

        for view in [searchField, pictureButton, scrollView, noMatchView, messageLabel] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        let bar = layout.searchHeight
        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 5),
            searchField.centerYAnchor.constraint(equalTo: topAnchor, constant: bar / 2),
            pictureButton.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 6),
            pictureButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -5),
            pictureButton.centerYAnchor.constraint(equalTo: searchField.centerYAnchor),
            scrollView.topAnchor.constraint(equalTo: topAnchor, constant: bar + 1),
            scrollView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 1),
            scrollView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -1),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -1),
            noMatchView.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            noMatchView.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            noMatchView.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -16),
            messageLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            messageLabel.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -24),
        ])
        // Tab: the search, "Your Picture…", the grid.
        searchField.nextKeyView = pictureButton
        pictureButton.nextKeyView = grid
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return isEnabled ? super.hitTest(point) : nil
    }

    /// A field's look: its fill, a hairline around it and one under the search. While a file
    /// is over the icons, an accent outline.
    override func draw(_ dirtyRect: NSRect) {
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 7, yRadius: 7)
        NSColor.textBackgroundColor.withAlphaComponent(0.6).setFill()
        outline.fill()
        NSColor.separatorColor.setFill()
        let line = isFlipped ? ShortcutIconChooserLayout.searchHeight : bounds.height - ShortcutIconChooserLayout.searchHeight - 1
        NSRect(x: 0, y: line, width: bounds.width, height: 1).fill()
        (isDropTarget ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        outline.lineWidth = isDropTarget ? 2 : 1
        outline.stroke()
    }

    override func layout() {
        super.layout()
        // The grid as tall as its content. (The collection view does it by itself in a
        // window; before it is in one, a scroll to the selection has no room otherwise.)
        if grid.frame.width != scrollView.contentSize.width {
            grid.setFrameSize(NSSize(width: scrollView.contentSize.width, height: grid.frame.height))
            grid.collectionViewLayout?.invalidateLayout()
        }
        if let content = grid.collectionViewLayout?.collectionViewContentSize {
            let size = NSSize(width: scrollView.contentSize.width, height: max(content.height, scrollView.contentSize.height))
            if grid.frame.size != size {
                grid.setFrameSize(size)
            }
        }
        guard scrollsToSelectionOnLayout, scrollView.contentSize.height > 0 else { return }
        scrollsToSelectionOnLayout = false
        // The icon of the moment in the middle of the view, before the grid makes the items
        // it shows.
        guard let selected = grid.selectionIndexPaths.first,
              let frame = grid.collectionViewLayout?.layoutAttributesForItem(at: selected)?.frame else { return }
        let clip = scrollView.contentView
        let top = min(max(0, frame.midY - clip.bounds.height / 2), max(0, grid.frame.height - clip.bounds.height))
        clip.scroll(to: NSPoint(x: 0, y: top))
        scrollView.reflectScrolledClipView(clip)
        grid.needsLayout = true
    }
}

//
//  SettingsImportFlow.swift
//  Scrollio
//  The way from "Import…" to imported settings: what is read, the sheet about it
//  (SettingsImportSheet), the import at its "Import" (SettingsFileCenter: a backup first),
//  and what the sheet says when something cannot be done. Nothing changes before "Import"
//  is clicked in the sheet.
//
//  Two places ask this way: General (Settings file › Import… and Restore…, Settings from
//  Logi Options+) and the Welcome Guide's step for people who come from Logi Options+. Each
//  has a flow of its own and says what happens around it (`SettingsImportOwner`): the sheet
//  lies on the owner's window, and the owner shows what changed.
//

import Cocoa

/// Who asks for an import. The seams are read each time they are used: tests replace them.
protocol SettingsImportOwner: NSViewController {
    /// Reading a file, the preview, the import and the backups.
    var settingsFiles: SettingsFileCenter { get }
    /// Reads the settings of Logi Options+ off the main thread, and answers on it.
    var readOptionsPlus: SettingsImportFlow.OptionsPlusReader { get }
    /// Shows the sheet on the owner's window, and takes it away again.
    var presentSettingsSheet: (SettingsImportSheetViewController, NSViewController) -> Void { get }
    var dismissSettingsSheet: (SettingsImportSheetViewController) -> Void { get }

    /// The settings of Logi Options+ are being read, or no longer.
    func optionsPlusReadingDidChange()
    /// They could not be used; the sheet says why.
    func optionsPlusWasNotUsable()
    /// `contents` are in effect and the sheet is gone.
    func settingsWereImported(_ contents: SettingsFile.Contents)
}

final class SettingsImportFlow {

    typealias OptionsPlusReader = (@escaping (Result<OptionsPlusDocument, OptionsPlusProblem>) -> Void) -> Void
    typealias RingReader = (@escaping (OptionsPlusRings) -> Void) -> Void

    private weak var owner: SettingsImportOwner?
    /// The sheet that is up.
    private(set) var sheet: SettingsImportSheetViewController?
    /// The Undo of the window the sheet went up on.
    private weak var sheetUndoManager: UndoManager?
    /// The settings of Logi Options+ are being read (a tenth of a second).
    private(set) var isReading = false
    /// Counts the readings: the answer to one that was given up is not shown.
    private var reading = 0

    init(owner: SettingsImportOwner) {
        self.owner = owner
    }

    // MARK: - What the owners' seams do in the app

    /// The reader of the app. Under XCTest nothing is there unless a test says so.
    ///
    /// The answer comes from a timer, not from the block of the main queue: a sheet opens
    /// with it, and what the queue has to do must not wait behind that.
    static let readOptionsPlus: OptionsPlusReader = AppRuntime.isRunningXCTest
        ? { $0(.failure(.notFound)) }
        : { completion in
            DispatchQueue.global(qos: .userInitiated).async {
                let read = LogiCenter.optionsPlusDocument().flatMap { data in
                    Result { try OptionsPlusDocument(data) }.mapError { $0 as? OptionsPlusProblem ?? .notUnderstood }
                }
                let document = OptionsPlusDocument.joined(read, with: rings())
                DispatchQueue.main.async {
                    _ = CommonModesTimer.scheduled(withTimeInterval: 0, repeats: false) { _ in completion(document) }
                }
            }
        }
    /// Only the rings, for the Welcome Guide's picture of them. Nothing under XCTest.
    static let readRings: RingReader = AppRuntime.isRunningXCTest
        ? { $0(OptionsPlusRings()) }
        : { completion in
            DispatchQueue.global(qos: .userInitiated).async {
                let read = rings()
                DispatchQueue.main.async { completion(read) }
            }
        }
    /// The rings with the apps of this Mac they belong to. Not on the main thread.
    private static func rings() -> OptionsPlusRings {
        return OptionsPlusApplicationFinder().rings(LogiCenter.optionsPlusRings())
    }
    static let present: (SettingsImportSheetViewController, NSViewController) -> Void = { sheet, owner in
        guard owner.view.window != nil else { return }
        owner.presentAsSheet(sheet)
    }
    static let dismiss: (SettingsImportSheetViewController) -> Void = { sheet in
        sheet.presentingViewController?.dismiss(sheet)
    }

    private func text(_ key: String) -> String {
        return NSLocalizedString(key, comment: "")
    }

    // MARK: - A settings file

    /// Reads the file and shows the sheet about it: what it holds, with "Import", or why
    /// it cannot be used. Nothing changes before "Import" is clicked there.
    /// `source`: whose settings they are (`.thisMac`: one of "Restore…").
    func offerImport(of url: URL, from source: SettingsFile.Source) {
        guard let owner else { return }
        switch owner.settingsFiles.read(url, from: source) {
        case .failure(let problem):
            show(.problem(
                title: text("general-settings-problem-import-title"),
                text: LocalizedText.joined([SettingsFileText.explanation(of: problem), text("general-settings-problem-unchanged")])
            ))
        case .success(let contents):
            let sheet = show(.confirm(contents, fileName: url.lastPathComponent))
            sheet.onImport = { [weak self] in
                self?.importConfirmed(contents)
            }
        }
    }

    // MARK: - Logi Options+

    /// "Import…" of the settings of Logi Options+: reads them and shows the sheet about them,
    /// or why there is nothing to import. While they are read a second press does nothing.
    func offerOptionsPlus() {
        guard let owner, !isReading else { return }
        isReading = true
        reading += 1
        let asked = reading
        owner.optionsPlusReadingDidChange()
        owner.readOptionsPlus { [weak self] document in
            guard let self, self.isReading, self.reading == asked else { return }
            self.isReading = false
            guard let owner = self.owner else { return }
            owner.optionsPlusReadingDidChange()
            // (Another panel was opened meanwhile: that one stays.)
            guard owner.view.window?.attachedSheet == nil else { return }
            switch document {
            case .success(let document): self.offer(document)
            case .failure(let problem): self.show(problem)
            }
        }
    }

    /// The owner left the place that asked (the Welcome Guide went on or closed): the sheet
    /// goes, as with "Cancel", and an answer that is still on its way is not shown.
    func giveUp() {
        closeSheet()
        guard isReading else { return }
        isReading = false
        owner?.optionsPlusReadingDidChange()
    }

    /// The sheet with what comes over for one mouse. Another one is chosen in the sheet.
    private func offer(_ document: OptionsPlusDocument) {
        guard let owner else { return }
        let preview: OptionsPlusPreview
        switch owner.settingsFiles.previewOptionsPlus(document, mouse: nil) {
        case .success(let first): preview = first
        case .failure(let problem): return show(problem)
        }
        var selected = preview.selected
        let sheet = show(.optionsPlus(preview))
        sheet.onChooseMouse = { [weak self, weak sheet] index in
            guard case .success(let other)? = self?.owner?.settingsFiles.previewOptionsPlus(
                document, mouse: index, rings: sheet?.chosenRings
            ) else { return }
            selected = other.selected
            sheet?.show(.optionsPlus(other))
        }
        sheet.onImport = { [weak self] in
            guard let self, let owner = self.owner else { return }
            // Merged again with the settings as they are at the click: the menu bar can have
            // changed one while the sheet was open.
            switch owner.settingsFiles.previewOptionsPlus(document, mouse: selected, rings: self.sheet?.chosenRings) {
            case .success(let now): self.importConfirmed(now.merged)
            case .failure(let problem): self.show(problem)
            }
        }
    }

    private func show(_ problem: OptionsPlusProblem) {
        guard let owner else { return }
        owner.settingsFiles.noteOptionsPlus(problem)
        show(.problem(
            title: text("general-options-plus-problem-title"), text: SettingsFileText.explanation(of: problem)
        ))
        owner.optionsPlusWasNotUsable()
    }

    // MARK: - The sheet

    /// Puts a sheet up in place of the one that is.
    @discardableResult
    func show(_ content: SettingsImportSheetViewController.Content) -> SettingsImportSheetViewController {
        closeSheet()
        let sheet = SettingsImportSheetViewController(content: content)
        sheet.onClose = { [weak self] in
            self?.closeSheet()
        }
        self.sheet = sheet
        guard let owner else { return sheet }
        // The window's Undo as the sheet goes up: an import clears it, also should the
        // owner be out of the window by then.
        sheetUndoManager = owner.view.window?.undoManager
        owner.presentSettingsSheet(sheet, owner)
        return sheet
    }

    private func closeSheet() {
        guard let sheet else { return }
        self.sheet = nil
        sheetUndoManager = nil
        owner?.dismissSettingsSheet(sheet)
    }

    /// "Import" of the sheet: the current settings are saved, then the new ones are in
    /// effect everywhere. What the owner itself shows follows there; the panes of Settings
    /// read the settings when they are shown.
    private func importConfirmed(_ contents: SettingsFile.Contents) {
        guard let owner else { return }
        switch owner.settingsFiles.importSettings(contents) {
        case .failure(let problem):
            // The same sheet says why; "OK" closes it. The file was fine: it is the
            // import that could not be made.
            sheet?.onImport = nil
            sheet?.show(.problem(
                title: text("general-settings-problem-not-imported-title"),
                text: SettingsFileText.explanation(of: problem)
            ))
        case .success:
            // An Undo of "Remove Button" or "Remove App" would put an entry of the old
            // settings into the new ones.
            let undoManager = sheetUndoManager ?? owner.view.window?.undoManager
            closeSheet()
            undoManager?.removeAllActions()
            owner.settingsWereImported(contents)
        }
    }
}

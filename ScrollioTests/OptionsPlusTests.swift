//
//  OptionsPlusTests.swift
//  ScrollioTests
//
//  General › Settings from Logi Options+: that its store is read whole and left as it is,
//  what each of its settings becomes in Scrollio, that an import adds to the settings of
//  this Mac and takes nothing from them, and the row and the sheet.
//
//  The stores and documents here are made by the tests, in the form Options+ writes them and
//  with values of their own. Settings are kept in a store from `TestDefaults`.
//

import SQLite3
import XCTest
@testable import Scrollio_Debug

private typealias JSON = [String: Any]

// MARK: - What the tests share

/// Cards and documents in the form of Options+.
private enum Fixture {

    static let master3 = "mx-master-3-6b023"
    static let master3S = "mx-master-3s-2b034"

    static func card(_ id: String, _ name: String, _ macro: JSON? = nil, _ more: JSON = [:]) -> JSON {
        var card: JSON = ["id": "card_global_presets_" + id, "name": "ASSIGNMENT_NAME_" + name, "attribute": "MACRO_PLAYBACK"]
        card["macro"] = macro
        return card.merging(more) { $1 }
    }

    static func system(_ action: String) -> JSON {
        return card("x", action, ["type": "SYSTEM", "system": ["action": action]])
    }

    static func quickLaunch(_ action: String?) -> JSON {
        return card("x", action ?? "CALCULATOR", ["type": "QUICK_LAUNCH", "quickLaunch": action.map { ["action": $0] } ?? [:]])
    }

    static func media(_ usage: String) -> JSON {
        return card("x", usage, ["type": "MEDIA", "media": ["usage": usage]])
    }

    static func mouse(_ action: String, _ usage: Int? = nil) -> JSON {
        var mouse: JSON = ["action": action]
        mouse["hidUsage"] = usage
        return card("x", "MOUSE", ["type": "MOUSE", "mouse": mouse])
    }

    static func click(_ type: String?, _ modifiers: String...) -> JSON {
        var click = JSON(uniqueKeysWithValues: modifiers.map { ($0, true) })
        click["clickType"] = type
        return card("advanced_click", "ADVANCED_CLICK", ["type": "ADVANCED_CLICK", "advancedclick": click])
    }

    static func key(_ code: Int?, _ modifiers: [Int] = [], virtualKey: String? = nil) -> JSON {
        var keystroke: JSON = ["modifiers": modifiers]
        keystroke["code"] = code
        keystroke["virtualKeyId"] = virtualKey
        return card("keyboard_shortcut", "KEYBOARD_SHORTCUT", ["type": "KEYSTROKE", "keystroke": keystroke])
    }

    static let doNothing = card("do_nothing", "DONOTHING", ["type": "DO_NOTHING", "doNothing": JSON()])
    static let back = card("osx_back", "BACK", ["type": "MOUSE", "mouse": ["action": "OSX_GESTURE_BACK"]])
    static let forward = card("osx_forward", "FORWARD", ["type": "MOUSE", "mouse": ["action": "OSX_GESTURE_FORWARD"]])
    /// Set in Options+ to the plain buttons: what the mouse does without any app.
    static let plainBack = mouse("BUTTON", 4)
    static let plainForward = mouse("BUTTON", 5)
    static let middle = card("middle_button", "MIDDLE_BUTTON", ["type": "MOUSE", "mouse": ["action": "BUTTON", "hidUsage": 3]])
    static let modeShift = card("mode_shift", "MODE_SHIFT", JSON())
    static let ring = card("show_radial_menu", "SHOW_RADIAL_MENU", ["type": "SYSTEM", "system": ["action": "SHOW_RADIAL_MENU"]])

    /// The gesture button as Options+ sets it up: Mission Control up and on a click, App
    /// Exposé down, the desktops to the sides.
    static let windowNavigation: JSON = [
        "up": quickLaunch("MISSION_CONTROL"), "down": quickLaunch("APP_EXPOSE"), "click": quickLaunch("MISSION_CONTROL"),
        "left": system("SWITCH_BETWEEN_DESKTOPS_LEFT"), "right": system("SWITCH_BETWEEN_DESKTOPS_RIGHT"),
    ]

    static let mediaControl: JSON = [
        "up": media("VOLUME_UP"), "down": media("VOLUME_DOWN"), "click": media("PLAY_PAUSE"),
        "left": media("PREVIOUS_TRACK"), "right": media("NEXT_TRACK"),
    ]

    /// `selected` nil: left out, as a store does for the first set.
    static func gestures(_ selected: String?, _ cards: JSON) -> JSON {
        let key = selected ?? "window_navigation"
        var card = card("one_of_gesture_button", "GESTURE", nil, [
            "attribute": "ONE_OF",
            "nestedCards": [key: [
                "id": "card_global_presets_one_of_gesture_button_" + key, "name": "ASSIGNMENT_NAME_" + key.uppercased(),
                "attribute": "ADAPTER_4WAYS", "nestedCards": cards,
            ] as JSON],
        ])
        card["selectedNestedCard"] = selected
        return card
    }

    static func thumbWheel(_ id: String, _ name: String) -> JSON {
        return card(id, name, nil, ["attribute": "ADAPTER_2WAYS"])
    }

    static func pointer(_ value: Double?, highResolution: Bool = false) -> JSON {
        var active: JSON = ["dpiLevel": 1]
        active["value"] = value
        if highResolution { active["highResolutionSensorActive"] = true }
        return ["attribute": "MOUSE_SETTINGS", "mouseSettings": ["pointerSpeed": ["active": active]]]
    }

    static func wheel(_ smartShift: JSON) -> JSON {
        return ["attribute": "MOUSE_SCROLL_WHEEL_SETTINGS", "mouseScrollWheelSettings": ["dir": "NATURAL", "smartshift": smartShift] as JSON]
    }

    /// Every button of an MX Master as Options+ leaves it, but the gesture button.
    static let untouched: JSON = [
        "c82": middle, "c83": back, "c86": forward, "c196": modeShift,
        "thumb_wheel_adapter": thumbWheel("osx_horizontal_scroll", "HORIZONTAL_SCROLL"),
        "mouse_settings": pointer(nil), "mouse_scroll_wheel_settings": wheel(["isEnabled": true, "mode": "RATCHET", "sensitivity": 83]),
    ]

    struct App {
        let path: String
        var bundleID: String?
        var slots: [String: JSON] = [:]
    }

    static func assignments(_ slots: [String: JSON]) -> [JSON] {
        return slots.sorted { $0.key < $1.key }.flatMap { prefix, parts in
            parts.sorted { $0.key < $1.key }.map { part, card in ["slotId": "\(prefix)_\(part)", "card": card] as JSON }
        }
    }

    /// `slots`: by the mouse, then by the end of the slot's name.
    static func root(_ slots: [String: JSON], apps: [App] = [], schema: Int = 26) -> JSON {
        let general = OptionsPlusDocument.generalProfile
        var root: JSON = [
            "schema_version": schema, "some_new_key": ["a": 1],
            "profile-\(general)": ["id": general, "applicationId": general, "name": "PROFILE_NAME_DEFAULT", "assignments": assignments(slots)] as JSON,
        ]
        var keys = ["profile-\(general)"]
        var list: [JSON] = [["applicationId": general, "name": "APPLICATION_NAME_DESKTOP"]]
        for (index, app) in apps.enumerated() {
            let id = "app-\(index)"
            var entry: JSON = ["applicationId": id, "applicationPath": app.path, "name": (app.path as NSString).lastPathComponent]
            entry["bundleId"] = app.bundleID
            list.append(entry)
            // Options+ lists the profile of the app before the general one here: the order says nothing.
            keys.insert("profile-\(id)", at: 0)
            root["profile-\(id)"] = ["id": id, "applicationId": id, "assignments": assignments(app.slots)] as JSON
        }
        root["profile_keys"] = keys
        root["applications"] = ["applications": list]
        return root
    }

    static func data(_ root: JSON) -> Data {
        return try! JSONSerialization.data(withJSONObject: root)
    }

    static func document(_ slots: [String: JSON], apps: [App] = []) throws -> OptionsPlusDocument {
        return try OptionsPlusDocument(data(root(slots, apps: apps)))
    }
}

private func temporaryFolder(for test: XCTestCase) throws -> URL {
    let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("ScrollioTests-options-plus-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    test.addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
    return folder
}

// MARK: - The store

/// A database as Options+ keeps it: WAL mode, the document in the one row of `data`, the
/// connection open.
private final class Writer {
    private var connection: OpaquePointer?

    init(_ folder: URL) {
        XCTAssertEqual(sqlite3_open(folder.appendingPathComponent("settings.db").path, &connection), SQLITE_OK)
        run("PRAGMA journal_mode=WAL")
        run("PRAGMA wal_autocheckpoint=0")
        run("CREATE TABLE data(_id INTEGER PRIMARY KEY, _date_created datetime default current_timestamp, file BLOB NOT NULL)")
    }

    deinit { close() }

    func run(_ statement: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(sqlite3_exec(connection, statement, nil, nil, nil), SQLITE_OK, statement, file: file, line: line)
    }

    func write(_ document: Data) {
        var statement: OpaquePointer?
        XCTAssertEqual(sqlite3_prepare_v2(connection, "INSERT OR REPLACE INTO data(_id, file) VALUES (1, ?)", -1, &statement, nil), SQLITE_OK)
        document.withUnsafeBytes { bytes in
            XCTAssertEqual(sqlite3_bind_blob(statement, 1, bytes.baseAddress, Int32(bytes.count), nil), SQLITE_OK)
            XCTAssertEqual(sqlite3_step(statement), SQLITE_DONE)
        }
        sqlite3_finalize(statement)
    }

    /// Everything goes from the `-wal` into the database, and the `-wal` is emptied.
    func checkpoint() {
        run("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    func close() {
        sqlite3_close(connection)
        connection = nil
    }
}

final class OptionsPlusStoreTests: XCTestCase {

    private var folder: URL!
    private var temporary: URL!
    private var store: LogiOptionsPlusStore!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = try temporaryFolder(for: self)
        temporary = try temporaryFolder(for: self)
        store = LogiOptionsPlusStore(folder: folder, temporaryFolder: temporary)
        // (After every test, and before its folders are removed.)
        addTeardownBlock { [temporary = temporary!] in
            XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: temporary.path), [], "the copy is gone, whatever happened")
        }
    }

    private var database: URL { return folder.appendingPathComponent("settings.db") }
    private var log: URL { return folder.appendingPathComponent("settings.db-wal") }

    private func version(_ result: Result<Data, OptionsPlusProblem>) throws -> Int? {
        return (try JSONSerialization.jsonObject(with: result.get()) as? JSON)?["version"] as? Int
    }

    private func document(_ version: Int) -> Data {
        return Data(#"{"version":\#(version)}"#.utf8)
    }

    private func failure(_ result: Result<Data, OptionsPlusProblem>) -> OptionsPlusProblem? {
        guard case .failure(let problem) = result else { return nil }
        return problem
    }

    /// While Options+ runs, what was set last is only in `settings.db-wal`. (Read without
    /// that file the store gives the settings of before, or none at all.)
    func testTheNewestSettingsAreReadWhileOptionsPlusHasTheStoreOpen() throws {
        let writer = Writer(folder)
        writer.write(document(1))
        writer.checkpoint()
        writer.write(document(2))
        XCTAssertGreaterThan(try Data(contentsOf: log).count, 0, "the new document is in the -wal")
        XCTAssertEqual(try version(store.document()), 2)

        let alone = try temporaryFolder(for: self)
        try FileManager.default.copyItem(at: database, to: alone.appendingPathComponent("settings.db"))
        XCTAssertEqual(try version(LogiOptionsPlusStore(folder: alone, temporaryFolder: temporary).document()), 1, "what the database itself holds")
        writer.close()
    }

    /// After Options+ quit there is one file, and it is read as well.
    func testAStoreWithoutALogIsRead() throws {
        let writer = Writer(folder)
        writer.write(document(3))
        writer.close()
        // (The SQLite of macOS leaves an empty one behind, that of Options+ none.)
        XCTAssertEqual(try Data(contentsOf: log).count, 0)
        XCTAssertEqual(try version(store.document()), 3)
        try FileManager.default.removeItem(at: log)
        XCTAssertFalse(FileManager.default.fileExists(atPath: log.path))
        XCTAssertTrue(store.isThere)
        XCTAssertEqual(try version(store.document()), 3)
    }

    /// Reading leaves no trace in the folder of Options+: no file more or less, none changed.
    func testTheOriginalIsLeftAsItIs() throws {
        let writer = Writer(folder)
        writer.write(document(4))
        func state() throws -> [String: [AnyHashable]] {
            let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            return try Dictionary(uniqueKeysWithValues: names.map { name in
                let url = folder.appendingPathComponent(name)
                let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
                return (name, [try Data(contentsOf: url), attributes[.modificationDate] as? Date, attributes[.systemFileNumber] as? Int])
            })
        }
        let before = try state()
        XCTAssertEqual(Set(before.keys), ["settings.db", "settings.db-wal", "settings.db-shm"])
        XCTAssertEqual(try version(store.document()), 4)
        XCTAssertEqual(try state(), before)
        writer.close()
    }

    /// Options+ moves its `-wal` into the database between the two files being read: the two
    /// that were read do not belong together (the old database, an empty `-wal`), and both
    /// are read again.
    func testFilesThatChangeWhileTheyAreReadAreReadAgain() throws {
        let writer = Writer(folder)
        writer.write(document(1))
        writer.checkpoint()
        writer.write(document(2))
        var reads = 0
        store.beforeSecondFile = {
            reads += 1
            if reads == 1 { writer.checkpoint() }
        }
        XCTAssertEqual(try version(store.document()), 2, "not the document of before")
        XCTAssertEqual(reads, 2)

        // One that never rests is used as it was read the third time.
        reads = 0
        store.beforeSecondFile = { [self] in
            reads += 1
            writer.write(document(10 + reads))
            writer.checkpoint()
        }
        XCTAssertNotNil(try version(store.document()))
        XCTAssertEqual(reads, 3)
        writer.close()
    }

    func testWhatIsNoStoreOfOptionsPlusIsRefused() throws {
        // No folder, an empty one, a folder where the file should be.
        XCTAssertFalse(LogiOptionsPlusStore(folder: nil).isThere)
        XCTAssertEqual(failure(LogiOptionsPlusStore(folder: nil, temporaryFolder: temporary).document()), .notFound)
        XCTAssertFalse(store.isThere)
        XCTAssertEqual(failure(store.document()), .notFound)
        try FileManager.default.createDirectory(at: database, withIntermediateDirectories: false)
        XCTAssertFalse(store.isThere)
        XCTAssertEqual(failure(store.document()), .notFound)
        try FileManager.default.removeItem(at: database)

        // A link to a store, and a pipe nobody writes to: neither is opened, nothing waits.
        let elsewhere = try temporaryFolder(for: self)
        let writer = Writer(elsewhere)
        writer.write(document(5))
        writer.close()
        try FileManager.default.createSymbolicLink(at: database, withDestinationURL: elsewhere.appendingPathComponent("settings.db"))
        XCTAssertFalse(store.isThere)
        XCTAssertEqual(failure(store.document()), .notFound)
        try FileManager.default.removeItem(at: database)
        XCTAssertEqual(mkfifo(database.path, 0o600), 0)
        XCTAssertFalse(store.isThere)
        XCTAssertEqual(failure(store.document()), .notFound)
        try FileManager.default.removeItem(at: database)

        // The same for the second file.
        try FileManager.default.copyItem(at: elsewhere.appendingPathComponent("settings.db"), to: database)
        XCTAssertEqual(try version(store.document()), 5)
        XCTAssertEqual(mkfifo(log.path, 0o600), 0)
        XCTAssertEqual(failure(store.document()), .cannotRead(""))
        try FileManager.default.removeItem(at: log)

        // Too large, by one byte of a file that takes no room.
        let handle = try FileHandle(forWritingTo: database)
        try handle.truncate(atOffset: UInt64(LogiOptionsPlusStore.maximumDatabaseSize + 1))
        try handle.close()
        XCTAssertTrue(store.isThere)
        XCTAssertEqual(failure(store.document()), .cannotRead(""))

        // Empty, and no database at all.
        try Data().write(to: database)
        XCTAssertEqual(failure(store.document()), .cannotRead(""))
        try Data(repeating: 0x41, count: 5000).write(to: database)
        XCTAssertEqual(failure(store.document()), .notUnderstood)
    }

    func testADatabaseThatHoldsSomethingElseIsNotUnderstood() throws {
        func problem(_ fill: (Writer) -> Void) throws -> OptionsPlusProblem? {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
            let writer = Writer(folder)
            fill(writer)
            writer.close()
            return failure(store.document())
        }
        XCTAssertEqual(try problem { $0.run("DROP TABLE data") }, .notUnderstood)
        XCTAssertEqual(try problem { _ in }, .nothingToBring, "Options+ stored nothing yet")
        XCTAssertEqual(try problem { $0.write(Data("no JSON".utf8)) }, .notUnderstood)
        XCTAssertEqual(try problem { $0.write(Data("[1]".utf8)) }, .notUnderstood)
        XCTAssertEqual(try problem { $0.run("INSERT INTO data(file) VALUES (x'')") }, .notUnderstood)
        let large = Data("{\"a\":\"".utf8) + Data(repeating: 0x20, count: LogiOptionsPlusStore.maximumDocumentSize) + Data("\"}".utf8)
        XCTAssertEqual(try problem { $0.write(large) }, .notUnderstood)
        // A view that never ends in the place of the table: the query stops by itself.
        XCTAssertEqual(try problem {
            $0.run("DROP TABLE data")
            $0.run("CREATE VIEW data AS WITH RECURSIVE r(_id) AS (SELECT 1 UNION ALL SELECT _id + 1 FROM r) SELECT _id, x'7b7d' AS file FROM r")
        }, .notUnderstood)
    }

    /// The store is read on a dispatch queue, whose threads have a small stack: objects in
    /// objects by the hundred ran over it before the parser's own limit, and took the app
    /// with them. Such a document is refused before it is parsed, in the store and by itself.
    func testADeeplyNestedDocumentIsRefusedOffTheMainThread() throws {
        func nested(_ depth: Int, _ open: String = #"{"a":"#, _ close: String = "}") -> Data {
            return Data((String(repeating: open, count: depth) + "{}" + String(repeating: close, count: depth)).utf8)
        }
        let store = store!
        func offTheMainThread<Value>(_ body: @escaping () -> Value) -> Value {
            let done = expectation(description: "read")
            var value: Value!
            DispatchQueue.global(qos: .userInitiated).async {
                value = body()
                DispatchQueue.main.async { done.fulfill() }
            }
            wait(for: [done], timeout: 30)
            return value
        }
        let writer = Writer(folder)
        for document in [nested(500), nested(100_000), nested(480, "[", "]")] {
            writer.write(document)
            XCTAssertEqual(failure(offTheMainThread { store.document() }), .notUnderstood)
            let parsed = offTheMainThread { Result { try OptionsPlusDocument(document) } }
            guard case .failure(OptionsPlusProblem.notUnderstood) = parsed else { return XCTFail("read by itself") }
        }
        writer.close()
    }

    /// The document is in a table. A view of that name computes what it gives, and one step
    /// of it can take as long as it likes: this one ran for minutes.
    func testAViewInThePlaceOfTheTableIsRefusedAtOnce() throws {
        let writer = Writer(folder)
        writer.run("DROP TABLE data")
        writer.run("CREATE VIEW data AS WITH RECURSIVE r(_id) AS (SELECT 1 UNION ALL SELECT _id + 1 FROM r LIMIT 400) SELECT _id, randomblob(16000000) AS file FROM r")
        writer.close()
        let start = ProcessInfo.processInfo.systemUptime
        XCTAssertEqual(failure(store.document()), .notUnderstood)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 4)
    }

    /// A column that is computed is as good as a view, and so is a virtual table; a table by
    /// the name in other letters is the table.
    func testOnlyATableThatStoresItsDocumentIsRead() throws {
        let cases: [(statements: [String], isRead: Bool)] = [
            (["CREATE TABLE DATA(_id INTEGER PRIMARY KEY, file BLOB)", #"INSERT INTO data(file) VALUES (CAST('{"version":6}' AS BLOB))"#], true),
            (["CREATE TABLE data(_id INTEGER PRIMARY KEY, a, file AS (CAST('{\"version\":6}' AS BLOB)))", "INSERT INTO data(a) VALUES (1)"], false),
            (["CREATE TABLE data(_id INTEGER PRIMARY KEY, a, file AS (CAST('{\"version\":6}' AS BLOB)) STORED)", "INSERT INTO data(a) VALUES (1)"], false),
            (["CREATE VIRTUAL TABLE data USING fts5(_id, file)", #"INSERT INTO data(_id, file) VALUES (1, '{"version":6}')"#], false),
        ]
        for (statements, isRead) in cases {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path) {
                try FileManager.default.removeItem(at: folder.appendingPathComponent(name))
            }
            let writer = Writer(folder)
            (["DROP TABLE data"] + statements).forEach { writer.run($0) }
            writer.close()
            if isRead {
                XCTAssertEqual(try version(store.document()), 6, statements[0])
            } else {
                XCTAssertEqual(failure(store.document()), .notUnderstood, statements[0])
            }
        }
    }

    /// The queries end after two seconds, whatever is in the table. (Here after none: a table
    /// without an index has to be gone through for its newest row.)
    func testTheQueriesEndAfterTheirTime() throws {
        let writer = Writer(folder)
        writer.run("DROP TABLE data")
        writer.run("CREATE TABLE data(_id, file)")
        writer.run("WITH RECURSIVE r(n) AS (SELECT 1 UNION ALL SELECT n + 1 FROM r LIMIT 5000) INSERT INTO data SELECT n, CAST('{\"version\":' || n || '}' AS BLOB) FROM r")
        writer.close()
        XCTAssertEqual(store.maximumQueryTime, 2)
        XCTAssertEqual(try version(store.document()), 5000)
        store.maximumQueryTime = 0
        XCTAssertEqual(failure(store.document()), .notUnderstood)
    }

    /// The levels are counted as the parser would meet them: not the brackets of a text, and
    /// not in an encoding where a letter can look like a quotation mark.
    func testTheLevelsOfADocumentAreCountedInItsBytes() {
        func isRead(_ text: String) -> Bool { return OptionsPlusDocument.json(Data(text.utf8)) != nil }
        func nested(_ depth: Int) -> String { return String(repeating: #"{"a":"#, count: depth) + "1" + String(repeating: "}", count: depth) }
        XCTAssertTrue(isRead(nested(OptionsPlusDocument.maximumDepth)))
        XCTAssertFalse(isRead(nested(OptionsPlusDocument.maximumDepth + 1)))
        let brackets = String(repeating: "[{", count: 300)
        XCTAssertTrue(isRead(#"{"a":"\#(brackets)","b":"\"\#(brackets)\\","c":[1]}"#))
        XCTAssertFalse(isRead(#"{"a":"\"","b":\#(nested(200))}"#), "a quotation mark in a text ends none")
        XCTAssertTrue(isRead("{" + (0..<500).map { #""k\#($0)":{"a":[]}"# }.joined(separator: ",") + "}"), "beside each other they are not in each other")
        XCTAssertNotNil(try? JSONSerialization.jsonObject(with: XCTUnwrap(#"{"a":"∀"}"#.data(using: .utf16LittleEndian))), "the parser knows other encodings")
        XCTAssertNil(OptionsPlusDocument.json(#"{"a":"∀"}"#.data(using: .utf16LittleEndian)!))
    }

    /// The Mac the tests run on may have Options+: its settings are out of reach here.
    func testTheAppsOwnStoreIsOutOfReachUnderXCTest() {
        XCTAssertNil(LogiOptionsPlusStore.live.folder)
        XCTAssertFalse(LogiCenter.hasOptionsPlusSettings)
    }

    /// Every button is stored under Logitech's code, which is also the one it has over a
    /// receiver; the left and the right button have none.
    func testAControlIsStoredUnderItsLogitechCode() {
        XCTAssertEqual([82, 83, 86, 195, 196, 416, 253].map(LogiCenter.code(ofControl:)), [1005, 1006, 1007, 1000, 1001, 2416, 2253])
        for none in [80, 81, 0, -1, 65_536] {
            XCTAssertNil(LogiCenter.code(ofControl: none), "\(none)")
        }
    }
}

// MARK: - The document

final class OptionsPlusDocumentTests: XCTestCase {

    func testAMouseIsNamedAsOptionsPlusNamesIt() {
        let names: [(String, String, String)] = [
            ("mx-master-3-6b023", "MX Master 3", "6b023"), ("mx-master-3s-2b034", "MX Master 3S", "2b034"),
            ("mx-master-4-for-business-2b048", "MX Master 4 for Business", "2b048"), ("mx-anywhere-2s-6b01a", "MX Anywhere 2S", "6b01a"),
            ("mx-vertical-mini-2b031", "Lift", "2b031"), ("mx-vertical-mini-for-business-2b033", "Lift for Business", "2b033"),
            ("mx-master-restage-6b017", "MX Master", "6b017"), ("m575s-2b041", "Ergo M575S", "2b041"),
            ("signature-ai-m750-2b040", "Signature AI M750", "2b040"), ("m720-triathlon-6b015", "M720 Triathlon", "6b015"),
            ("mobi-fold-2b045", "Mobi Fold", "2b045"), ("pop-mouse-2b030", "POP Mouse", "2b030"), ("odd", "Odd", ""),
        ]
        for (prefix, name, model) in names {
            let device = OptionsPlusDocument.device(of: prefix)
            XCTAssertEqual(device.name, name, prefix)
            XCTAssertEqual(device.model, model, prefix)
        }
    }

    /// Keyboards, the presenter and the Actions Ring have slots too, but no button of a mouse.
    func testOnlyMiceAreOffered() throws {
        let document = try Fixture.document([
            Fixture.master3S: ["c83": Fixture.back], "mx-anywhere-3-6b025": ["c86": Fixture.forward], "mobi-fold-2b045": ["c83": Fixture.back],
            "mx-keys-6b35b": ["c199": Fixture.system("BRIGHTNESS_UP"), "keyboard_settings": JSON()],
            "radial-menu-virtual-device-10000000": ["c408": Fixture.system("COPY")],
            "spotlight-eb503": ["c216": Fixture.media("PLAY_PAUSE")],
        ])
        XCTAssertEqual(document.mice.map(\.name), ["MX Anywhere 3", "MX Master 3S", "Mobi Fold"])
        // Two models of one name can be told apart.
        let twins = try Fixture.document(["mx-master-3-6b023": ["c83": Fixture.back], "mx-master-3-2b028": ["c83": Fixture.back]])
        XCTAssertEqual(twins.mice.map(\.name), ["MX Master 3", "MX Master 3 (2)"])
    }

    func testTheProfilesOfAMouseBeginWithTheOneForEveryApp() throws {
        let document = try Fixture.document(
            [Fixture.master3: ["c83": Fixture.back, "c195": Fixture.gestures(nil, Fixture.windowNavigation)], Fixture.master3S: ["c83": Fixture.back]],
            apps: [
                .init(path: "/Applications/VLC.app", bundleID: "org.videolan.vlc", slots: [Fixture.master3: ["c83": Fixture.key(80, [227])]]),
                .init(path: "/Applications/Notes.app", slots: [Fixture.master3S: ["c83": Fixture.key(4)]]),
            ]
        )
        let mouse = try XCTUnwrap(document.mice.first { $0.prefix == Fixture.master3 })
        let profiles = document.profiles(of: mouse)
        XCTAssertEqual(profiles.map(\.isGeneral), [true, false], "Notes has nothing for this mouse")
        XCTAssertEqual(profiles[0].buttons.map(\.control), [83, 195])
        XCTAssertEqual(profiles[1].applicationPath, "/Applications/VLC.app")
        XCTAssertEqual(profiles[1].applicationBundleID, "org.videolan.vlc")
        XCTAssertEqual(profiles[1].buttons.map(\.control), [83])
    }

    /// A later Options+ may write a newer version and more: what is known is read all the same.
    func testANewerDocumentIsReadAndASlotThatIsSwitchedOffIsNot() throws {
        var root = Fixture.root([Fixture.master3: ["c83": Fixture.key(4), "c86": Fixture.key(5), "c999_new": Fixture.back]], schema: 99)
        let key = "profile-\(OptionsPlusDocument.generalProfile)"
        var profile = try XCTUnwrap(root[key] as? JSON)
        var assignments = try XCTUnwrap(profile["assignments"] as? [JSON])
        let forward = try XCTUnwrap(assignments.firstIndex { ($0["slotId"] as? String)?.hasSuffix("_c86") == true })
        assignments[forward]["isDisabled"] = true
        assignments.append(["slotId": Fixture.master3 + "_c83", "card": Fixture.key(6)])
        profile["assignments"] = assignments
        root[key] = profile
        let document = try OptionsPlusDocument(Fixture.data(root))
        let buttons = document.profiles(of: document.mice[0])[0].buttons
        XCTAssertEqual(buttons.map(\.control), [83], "not the one that is off, and the first of a button")
        XCTAssertEqual(OptionsPlusCard.action(of: buttons[0].card, on: 83), .action("custom::0:0", nil))
    }

    func testWhatIsNoDocumentIsNotUnderstood() {
        func problem(_ data: Data) -> OptionsPlusProblem? {
            do { _ = try OptionsPlusDocument(data) } catch { return error as? OptionsPlusProblem }
            return nil
        }
        XCTAssertEqual(problem(Data()), .notUnderstood)
        XCTAssertEqual(problem(Data("[]".utf8)), .notUnderstood)
        // What Options+ stores in its first seconds.
        XCTAssertEqual(problem(Data(#"{"schema_version":26,"first_time_run":true,"brand":"Logitech"}"#.utf8)), .notUnderstood)
        XCTAssertEqual(problem(Data(#"{"profile_keys":["profile-x"]}"#.utf8)), .notUnderstood, "no profile for every app")
        let general = OptionsPlusDocument.generalProfile
        XCTAssertEqual(problem(Fixture.data(["profile_keys": ["profile-a"], "profile-a": ["id": "a", "applicationId": "a"]])), .notUnderstood)
        let many = (0...OptionsPlusDocument.maximumEntries).map { ["slotId": "\(Fixture.master3)_c\($0)", "card": JSON()] as JSON }
        XCTAssertEqual(problem(Fixture.data(["profile_keys": ["p", "profile-a"], "profile-a": ["id": general, "assignments": many] as JSON])), .notUnderstood)
        XCTAssertNil(problem(Fixture.data(["profile_keys": ["p", "profile-a"], "profile-a": ["id": general, "assignments": Array(many.dropLast())] as JSON])))
    }

    /// Any value may have any type: nothing of it is believed, and nothing crashes.
    func testValuesOfAnotherTypeArePassedOver() throws {
        let odd = ["null", "7", "-1e999", "1e999", #""text""#, "[]", "[[1],{}]", "{}", #"{"action":{"action":[]}}"#, "true"]
        let general = OptionsPlusDocument.generalProfile
        for value in odd {
            let texts = [
                #"{"profile_keys":\#(value)}"#,
                #"{"profile_keys":["profile-a",\#(value)],"profile-a":\#(value)}"#,
                #"{"profile_keys":["profile-a"],"applications":\#(value),"profile-a":{"id":"\#(general)","assignments":\#(value)}}"#,
                #"{"profile_keys":["profile-a"],"applications":{"applications":[\#(value)]},"profile-a":{"id":"\#(general)","assignments":[\#(value)]}}"#,
            ]
            for text in texts {
                _ = try? OptionsPlusDocument(Data(text.utf8))
            }
            // In the place of every value of a whole document.
            let paths = ["card", "macro", "type", "mouse", "keystroke", "code", "modifiers", "nestedCards", "selectedNestedCard", "attribute", "id", "name",
                         "mouseSettings", "active", "value", "smartshift", "sensitivity", "scrollForce", "mode"]
            for path in paths {
                let slots = [
                    #"{"slotId":"\#(Fixture.master3)_c82","card":{"id":"x","name":"n","attribute":"MACRO_PLAYBACK","macro":{"type":"KEYSTROKE","keystroke":{"code":4,"modifiers":[227]}}}}"#,
                    #"{"slotId":"\#(Fixture.master3)_c83","card":{"id":"x","macro":{"type":"MOUSE","mouse":{"action":"BUTTON","hidUsage":4}}}}"#,
                    #"{"slotId":"\#(Fixture.master3)_c195","card":{"id":"x","attribute":"ONE_OF","selectedNestedCard":"a","nestedCards":{"a":{"nestedCards":{"up":{"id":"b"}}}}}}"#,
                    #"{"slotId":"\#(Fixture.master3)_mouse_settings","card":{"mouseSettings":{"pointerSpeed":{"active":{"value":0.5}}}}}"#,
                    #"{"slotId":"\#(Fixture.master3)_mouse_scroll_wheel_settings","card":{"mouseScrollWheelSettings":{"smartshift":{"isEnabled":true,"mode":"RATCHET","sensitivity":50,"isScrollForceEnabled":true,"scrollForce":3}}}}"#,
                ].joined(separator: ",")
                let whole = #"{"profile_keys":["profile-a"],"profile-a":{"id":"\#(general)","assignments":["# + slots + "]}}"
                let changed = whole.replacingOccurrences(of: #""\#(path)":("[^"]*"|[-0-9.]+|\[[^\]]*\])"#, with: #""\#(path)":\#(value)"#, options: .regularExpression)
                guard let document = try? OptionsPlusDocument(Data(changed.utf8)) else { continue }
                for mouse in document.mice {
                    let translation = OptionsPlusTranslation.make(document, mouse: mouse, world: .live)
                    XCTAssertTrue(JSONSerialization.isValidJSONObject(translation.settings), "\(path): \(value)")
                }
            }
        }
    }
}

// MARK: - The translation

final class OptionsPlusTranslationTests: XCTestCase {

    /// This Mac as the app asks it, with every app there.
    private var world: OptionsPlusTranslation.World = {
        var world = OptionsPlusTranslation.World.live
        world.appExists = { _ in true }
        return world
    }()

    private func action(_ card: JSON, on control: Int = 416) -> OptionsPlusAction {
        return OptionsPlusCard.action(of: card, on: control)
    }

    private func translation(
        _ slots: JSON, prefix: String = Fixture.master3, apps: [(path: String, slots: JSON)] = []
    ) throws -> OptionsPlusTranslation {
        let document = try Fixture.document([prefix: slots], apps: apps.map { .init(path: $0.path, slots: [prefix: $0.slots]) })
        return OptionsPlusTranslation.make(document, mouse: try XCTUnwrap(document.mice.first), world: world)
    }

    private func contents(_ translation: OptionsPlusTranslation) throws -> SettingsFile.Contents {
        return try SettingsFile.read(OptionsPlusTranslation.file(translation.settings)).get()
    }

    private func names(_ bindings: [ButtonBinding]?) -> [UInt16: String] {
        return Dictionary(uniqueKeysWithValues: (bindings ?? []).map { ($0.triggerEvent.code, $0.systemShortcutName) })
    }

    // MARK: Cards

    /// What a button does by itself is no setting of the user's; on another button it is. Back
    /// and Forward are not among it: the swipe they are comes from Options+.
    func testWhatTheMouseDoesByItselfIsNotBroughtOver() {
        let own: [(Int, JSON)] = [
            (82, Fixture.middle), (82, Fixture.click("MIDDLE_CLICK")), (83, Fixture.plainBack), (86, Fixture.plainForward),
            (196, Fixture.modeShift),
            (253, Fixture.card("change_pointer_speed", "CHANGE_POINTER_SPEED", JSON())),
            (237, Fixture.card("toggle_precision_mode", "PRECISION_MODE", JSON())),
            (91, Fixture.system("SCROLL_LEFT")), (93, Fixture.system("SCROLL_RIGHT")),
        ]
        for (control, card) in own {
            XCTAssertEqual(action(card, on: control), .nothingSet, "\(control)")
        }
        let elsewhere: [(JSON, String)] = [
            (Fixture.middle, "mouseMiddleClick"), (Fixture.back, "navigateBack"), (Fixture.forward, "navigateForward"),
            (Fixture.modeShift, "logiSmartShiftToggle"), (Fixture.card("change_pointer_speed", "X", JSON()), "logiPointerSpeedCycle"),
            (Fixture.card("toggle_precision_mode", "X", JSON()), "pointerPrecise"),
        ]
        for (card, name) in elsewhere {
            XCTAssertEqual(action(card), .action(name, nil), name)
        }
        // What Options+ itself does with a button nobody set: known on that button only.
        let factory: [(Int, JSON)] = [
            (83, Fixture.back), (86, Fixture.forward), (416, Fixture.ring), (195, Fixture.gestures(nil, Fixture.windowNavigation)),
        ]
        for (control, card) in factory {
            XCTAssertTrue(OptionsPlusCard.isFactory(action(card, on: control), on: control), "\(control)")
            XCTAssertFalse(OptionsPlusCard.isFactory(action(card, on: 82), on: 82), "\(control) on the middle button is set")
        }
        let changed = Fixture.gestures(nil, Fixture.windowNavigation.merging(["down": Fixture.quickLaunch("LAUNCHPAD")]) { $1 })
        for (control, card) in [(83, Fixture.forward), (83, Fixture.system("COPY")), (195, changed), (195, Fixture.system("COPY"))] {
            XCTAssertFalse(OptionsPlusCard.isFactory(action(card, on: control), on: control))
        }
    }

    func testClicks() {
        for (usage, name) in [(1, "mouseLeftClick"), (2, "mouseRightClick"), (3, "mouseMiddleClick"), (4, "mouseBackClick"), (5, "mouseForwardClick")] {
            XCTAssertEqual(action(Fixture.mouse("BUTTON", usage)), .action(name, nil))
        }
        XCTAssertEqual(action(Fixture.mouse("BUTTON", 25)), .leftOut("Mouse"))
        XCTAssertEqual(action(Fixture.mouse("BUTTON_DOUBLE_CLICK", 1)), .leftOut("Mouse"))
        XCTAssertEqual(action(Fixture.click(nil)), .action("mouseLeftClick", nil), "a single click is the value that is left out")
        XCTAssertEqual(action(Fixture.click("RIGHT_CLICK")), .action("mouseRightClick", nil))
        XCTAssertEqual(action(Fixture.click("MIDDLE_CLICK")), .action("mouseMiddleClick", nil))
        XCTAssertEqual(action(Fixture.click(nil, "isWinEnabled")), .action("custom::mouse:0:1048576", nil), "⌘")
        XCTAssertEqual(action(Fixture.click("RIGHT_CLICK", "isShiftEnabled", "isCtrlEnabled", "isAltEnabled")), .action("custom::mouse:1:917504", nil))
        XCTAssertEqual(action(Fixture.click("MIDDLE_CLICK", "isWinEnabled"), on: 82), .action("custom::mouse:2:1048576", nil))
        XCTAssertEqual(action(Fixture.click("DOUBLE_CLICK")), .leftOut("Advanced Click"))
    }

    func testListedActions() {
        let table: [(JSON, String)] = [
            (Fixture.media("VOLUME_UP"), "volumeUp"), (Fixture.media("VOLUME_DOWN"), "volumeDown"), (Fixture.media("MUTE"), "volumeMute"),
            (Fixture.media("PLAY_PAUSE"), "mediaPlayPause"), (Fixture.media("NEXT_TRACK"), "mediaNextTrack"),
            (Fixture.media("PREVIOUS_TRACK"), "mediaPreviousTrack"),
            (Fixture.card("x", "X", ["type": "AUDIO", "audio": ["action": "MUTE_SPEAKERS"]]), "volumeMute"),
            (Fixture.quickLaunch("MISSION_CONTROL"), "missionControl"),
            // Scrollio's stored name for Launchpad is "appExpose".
            (Fixture.quickLaunch("LAUNCHPAD"), "appExpose"),
            (Fixture.system("SHOW_DESKTOP"), "showDesktop"), (Fixture.system("SWITCH_BETWEEN_DESKTOPS_LEFT"), "moveSpaceLeft"),
            (Fixture.system("SWITCH_BETWEEN_DESKTOPS_RIGHT"), "moveSpaceRight"), (Fixture.system("SWITCH_APPS"), "switchApp"),
            (Fixture.system("SHIFT_SWITCH_APPS"), "switchAppReverse"), (Fixture.system("CLOSE"), "closeWindow"),
            (Fixture.system("MINIMIZE"), "minimizeWindow"), (Fixture.system("MAXIMIZE"), "windowFill"),
            (Fixture.system("FULLSCREEN"), "toggleFullScreen"), (Fixture.system("COPY"), "copy"), (Fixture.system("PASTE"), "paste"),
            (Fixture.system("UNDO"), "undo"), (Fixture.system("REDO"), "redo"), (Fixture.system("LOCK"), "lockScreen"),
            (Fixture.system("ENABLE_DICTATION"), "dictation"), (Fixture.system("DO_NOT_DISTURB"), "doNotDisturb"),
            (Fixture.system("BRIGHTNESS_UP"), "brightnessUp"), (Fixture.system("BRIGHTNESS_DOWN"), "brightnessDown"),
            (Fixture.system("SHOW_RADIAL_MENU"), "shortcutRing"), (Fixture.system("SMART_ZOOM"), "smartZoom"),
        ] + [("osx_cut", "cut"), ("osx_copy", "copy"), ("osx_paste", "paste"), ("osx_undo", "undo"), ("osx_redo", "redo"),
             ("osx_search", "spotlight"), ("osx_emojis_menu", "characterViewer"), ("osx_close_tab", "closeWindow")].map { id, name in
            (Fixture.card(id, "X", ["type": "KEYSTROKE", "keystroke": ["code": 29, "modifiers": [227]] as JSON]), name)
        }
        for (card, name) in table {
            XCTAssertEqual(action(card), .action(name, nil), name)
            // Every one is an action this version runs.
            let binding = ButtonBinding(triggerEvent: RecordedEvent(type: .mouse, code: 1000, modifiers: 0, deviceFilter: nil), systemShortcutName: name)
            XCTAssertTrue(StoredAction.isKnown(binding) || !SystemShortcut.isOffered(name), name)
        }
        for name in ["SLEEP", "EJECT", "SHUT_DOWN", "LAUNCH_SIRI", "SOMETHING_NEW"] {
            guard case .leftOut = action(Fixture.system(name)) else { return XCTFail(name) }
        }
        // The older spelling of a part's name.
        XCTAssertEqual(action(Fixture.card("x", "X", ["type": "QUICK_LAUNCH", "quick_launch": ["action": "MISSION_CONTROL"]])), .action("missionControl", nil))
    }

    /// App Exposé and Look Up are keys of macOS, with a name so that a row says what they are.
    func testAppExposeIsNotLaunchpad() {
        let expected = OptionsPlusAction.action("custom::125:8650752", ShortcutLabel(name: "App Exposé", icon: .symbol("macwindow.on.rectangle")))
        XCTAssertEqual(action(Fixture.quickLaunch("APP_EXPOSE")), expected)
        XCTAssertEqual(action(Fixture.system("APP_EXPOSE")), expected)
        XCTAssertEqual(action(Fixture.system("LOOK_UP")), .action("custom::2:1310720", ShortcutLabel(name: "Look Up", icon: .symbol("text.magnifyingglass"))))
        for symbol in ["macwindow.on.rectangle", "text.magnifyingglass"] {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }

    func testRecordedKeys() {
        XCTAssertEqual(action(Fixture.key(47, [225, 227])), .action("custom::33:1179648", nil), "⇧⌘[")
        XCTAssertEqual(action(Fixture.key(80, [231])), .action("custom::123:9437184", nil), "⌘← with Fn, as the recorder stores an arrow")
        XCTAssertEqual(action(Fixture.key(4, [224, 228])), .action("custom::0:262144", nil), "left and right ⌃ are one")
        XCTAssertEqual(action(Fixture.key(76)), .action("custom::117:8388608", nil), "Forward Delete")
        for (usage, name) in [(224, "modifierControl"), (225, "modifierShift"), (226, "modifierOption"), (231, "modifierCommand")] {
            XCTAssertEqual(action(Fixture.key(nil, [usage])), .action(name, nil))
        }
        for odd in [Fixture.key(nil, [224, 225]), Fixture.key(nil), Fixture.key(57), Fixture.key(4, [99])] {
            XCTAssertEqual(action(odd), .leftOut("Keyboard Shortcut"))
        }
        // The table against the names of the key codes.
        let named: [Int: UInt16] = [
            58: KeyCode.F1, 59: KeyCode.F2, 60: KeyCode.F3, 61: KeyCode.F4, 62: KeyCode.F5, 63: KeyCode.F6, 64: KeyCode.F7, 65: KeyCode.F8,
            66: KeyCode.F9, 67: KeyCode.F10, 68: KeyCode.F11, 69: KeyCode.F12, 104: KeyCode.F13, 105: KeyCode.F14, 106: KeyCode.F15,
            107: KeyCode.F16, 108: KeyCode.F17, 109: KeyCode.F18, 110: KeyCode.F19, 111: KeyCode.F20, 41: KeyCode.escape,
            79: KeyCode.arrowRight, 80: KeyCode.arrowLeft, 81: KeyCode.arrowDown, 82: KeyCode.arrowUp,
        ]
        for (usage, code) in named { XCTAssertEqual(OptionsPlusCard.keyCodes[usage], code, "\(usage)") }
        for (index, letter) in "abcdefghijklmnopqrstuvwxyz".enumerated() {
            XCTAssertEqual(OptionsPlusCard.keyCodes[4 + index], KeyCode.usLetterKeyCodes[String(letter)], String(letter))
        }
        for (index, sign) in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "↩", "⎋", "⌫", "↹", "⎵", "-", "=", "[", "]", "\\"].enumerated() {
            XCTAssertEqual(OptionsPlusCard.keyCodes[30 + index].flatMap { KeyCode.keyMap[$0] }, sign)
        }
        for (index, sign) in [";", "'", "`", ",", ".", "/"].enumerated() {
            XCTAssertEqual(OptionsPlusCard.keyCodes[51 + index].flatMap { KeyCode.keyMap[$0] }, sign)
        }
        for number in 1...9 {
            XCTAssertEqual(OptionsPlusCard.keyCodes[88 + number].flatMap { KeyCode.keyMap[$0] }, "Keypad \(number)")
        }
        XCTAssertEqual(OptionsPlusCard.keyCodes[98].flatMap { KeyCode.keyMap[$0] }, "Keypad 0")
        XCTAssertEqual(OptionsPlusCard.keyCodes[83].flatMap { KeyCode.keyMap[$0] }, "Keypad Clear")
        XCTAssertEqual(OptionsPlusCard.keyCodes[103].flatMap { KeyCode.keyMap[$0] }, "Keypad =")
    }

    /// A card names its key twice, by its place and by what it types ("virtualKeyId"), and
    /// Options+ presses the second. Taken by its place alone, "Z" from Options+'s list of keys
    /// was a Y on a German keyboard, and its ⌘R (Refresh) was ⌘P on Dvorak.
    func testAKeyIsTheOneOptionsPlusPressesOnTheLayoutInUse() {
        func layout(_ moved: [CGKeyCode: String], command: [CGKeyCode: String]? = nil) -> KeyboardLayoutLayers {
            var layers = KeyboardLayoutLayers.us
            layers.plain.merge(moved) { $1 }
            layers.command = command ?? layers.plain
            return layers
        }
        let us = KeyboardLayoutLayers.us
        let german = layout([6: "y", 16: "z", 33: "ü", 30: "+", 41: "ö", 39: "ä", 44: "-", 27: "ß", 24: "´", 42: "#", 50: "<"])
        let french = layout([0: "q", 12: "a", 6: "w", 13: "z", 41: "m", 46: ",", 43: ";", 47: ":", 44: "=", 24: "-", 18: "&", 21: "'"])
        let dvorak = layout([15: "p", 31: "r", 17: "y", 40: "t", 35: "l", 37: "n", 14: ".", 2: "e"])
        let dvorakQwertyCommand = layout(dvorak.plain, command: us.plain)
        func key(_ usage: Int, _ name: String?, _ modifiers: [Int] = [], on layout: KeyboardLayoutLayers) -> CGKeyCode? {
            SuggestionFixtures.use(layout, id: "made up", for: self)
            guard case .action(let name, _) = action(Fixture.key(usage, modifiers, virtualKey: name)) else { return nil }
            return ShortcutRingPlace.keyCombination(named: name)?.code
        }
        // From Options+'s own list: the place and the name are those of a US keyboard.
        XCTAssertEqual(key(29, "VK_Z", on: us), 6)
        XCTAssertEqual(key(29, "VK_Z", on: german), 16)
        XCTAssertEqual(key(4, "VK_A", on: french), 12)
        XCTAssertEqual(key(21, "VK_R", [227], on: dvorak), 31, "⌘R")
        XCTAssertEqual(key(21, "VK_R", [227], on: dvorakQwertyCommand), 15, "⌘R, where ⌘ has the keys of QWERTY")
        XCTAssertEqual(key(45, "VK_MINUS", on: german), 44)
        XCTAssertEqual(key(30, "VK_1", on: french), 18, "no key types it alone: its US key")
        // Recorded on the layout in use: the place is the key that was pressed.
        XCTAssertEqual(key(28, "VK_Z", [227], on: german), 16, "Z")
        XCTAssertEqual(key(20, "VK_A", [227], on: french), 12, "A")
        XCTAssertEqual(key(51, "VK_COMMA", [227], on: french), 41, "M, which Options+ calls a comma")
        XCTAssertEqual(key(51, "VK_SEMICOLON", [227], on: german), 41, "Ö")
        // Recorded on another layout: what it typed there.
        XCTAssertEqual(key(28, "VK_Z", [227], on: us), 6, "Z of a German keyboard")
        XCTAssertEqual(key(4, "VK_Q", [224, 227], on: us), 12, "Options+'s own ⌃⌘Q, recorded on a French keyboard")
        // A key that types nothing, and cards without a name, or with one that is not known.
        for layout in [us, german, french] {
            XCTAssertEqual(key(80, "VK_LEFT", [227], on: layout), 123)
            XCTAssertEqual(key(29, nil, [227], on: layout), 6)
            XCTAssertEqual(key(29, "", [227], on: layout), 6)
            XCTAssertEqual(key(100, "VK_OEM_102", on: layout), 10)
        }
    }

    func testScreenshots() {
        func capture(_ area: String, _ destination: String) -> JSON {
            return Fixture.card("osx_screen_capture", "SCREEN_CAPTURE", ["type": "SCREEN_CAPTURE", "screenCapture": ["areatocapture": area, "destinationfolder": destination]])
        }
        XCTAssertEqual(action(capture("CAPTURE_SCREEN", "CAPTURE_FILE")), .action("screenshot", nil))
        XCTAssertEqual(action(capture("CAPTURE_REGION", "CAPTURE_FILE")), .action("screenshotSelection", nil))
        XCTAssertEqual(action(capture("CAPTURE_SCREEN", "CAPTURE_CLIPBOARD")), .action("custom::20:1441792", nil))
        XCTAssertEqual(action(capture("CAPTURE_REGION", "CAPTURE_CLIPBOARD")), .action("custom::21:1441792", nil))
        XCTAssertEqual(action(capture("CAPTURE_WINDOW", "CAPTURE_FILE")), .leftOut("Screen Capture"))
    }

    /// What Options+ opens is opened; a script is a file here too, never one to run.
    func testWhatIsOpened() {
        func open(_ path: String) -> OptionsPlusAction {
            return action(Fixture.card("open_file", "OPEN_FILE", ["type": "OPEN_FILE_FOLDER", "openFileFolder": ["path": path]]))
        }
        func page(_ url: String) -> OptionsPlusAction {
            return action(Fixture.card("osx_open_web_page", "OPEN_WEB_PAGE", ["type": "OPEN_WEB_PAGE", "openWebPage": ["url": url]]))
        }
        XCTAssertEqual(open("/Applications/Notes.app"), .open(.init(path: "/Applications/Notes.app", bundleID: nil, arguments: "", kind: .application)))
        XCTAssertEqual(open("/Users/someone/Documents/"), .open(.init(path: "/Users/someone/Documents", bundleID: nil, arguments: "", kind: .file)))
        for script in ["/Users/someone/sync.sh", "/usr/bin/osascript", "/tmp/a.command"] {
            XCTAssertEqual(open(script), .open(.init(path: script, bundleID: nil, arguments: "", kind: .file)), script)
        }
        for odd in ["", "notes.app", "~/x", "/" + String(repeating: "a", count: 2000)] {
            XCTAssertEqual(open(odd), .leftOut("Open File"))
        }
        XCTAssertEqual(page("example.com/a"), .open(.init(path: "https://example.com/a", bundleID: nil, arguments: "", kind: .url)))
        for odd in ["", "file:///etc/passwd", "two words"] {
            XCTAssertEqual(page(odd), .leftOut("Open Web Page"))
        }
        XCTAssertEqual(action(Fixture.quickLaunch(nil)), action(Fixture.quickLaunch("CALCULATOR")))
        for name in ["CALCULATOR", "SYSTEM_PREFERENCES"] {
            guard case .open(let app) = action(Fixture.quickLaunch(name)) else { return XCTFail(name) }
            XCTAssertTrue(FileManager.default.fileExists(atPath: app.path), app.path)
            XCTAssertEqual(Bundle(path: app.path)?.bundleIdentifier, app.bundleID)
        }
    }

    func testWhatHasNoCounterpartIsNamedAsOptionsPlusNamesIt() {
        let cards: [(JSON, String)] = [
            (Fixture.card("x", "TOGGLE_MIC", ["type": "AUDIO", "audio": ["action": "MUTE_MICROPHONE"]]), "Toggle Mic"),
            (Fixture.card("x", "EMOJI", ["type": "TEXT_BLOCK", "textBlock": ["text": "secret"]]), "Emoji"),
            (Fixture.card("osx_type_to_siri", "TYPE_TO_SIRI", ["type": "DO_NOTHING"]), "Type to Siri"),
            (["attribute": "MACRO_REF", "name": "My macro"], "Smart Action"),
            (["name": String(repeating: "a", count: 200)], String(repeating: "a", count: 60)),
            (["id": "card_new_thing"], "Card New Thing"),
        ]
        for (card, name) in cards {
            XCTAssertEqual(action(card), .leftOut(name))
        }
        XCTAssertEqual(action(Fixture.doNothing), .doNothing)
    }

    // MARK: The mouse

    /// A mouse nobody set up brings what ends with Options+, Back, Forward and its gesture
    /// button, and nothing else.
    func testTheDefaultsOfOptionsPlusBringOnlyWhatEndsWithIt() throws {
        let plain = Fixture.untouched.merging(["c83": Fixture.plainBack, "c86": Fixture.plainForward]) { $1 }
        XCTAssertTrue(try self.translation(plain).isEmpty)
        let buttons = try self.translation(Fixture.untouched)
        XCTAssertEqual(names(try contents(buttons).bindings), [1006: "navigateBack", 1007: "navigateForward"])
        XCTAssertEqual([buttons.count, buttons.chosenCount], [2, 0])
        let translation = try translation(Fixture.untouched.merging(["c195": Fixture.gestures(nil, Fixture.windowNavigation)]) { $1 })
        XCTAssertEqual(translation.leftOut, [])
        XCTAssertEqual([translation.count, translation.chosenCount], [4, 0])
        let contents = try contents(translation)
        XCTAssertEqual(contents.groups, [.buttons, .gesture])
        XCTAssertEqual(names(contents.bindings), [1000: "mouseGestureNavigation", 1006: "navigateBack", 1007: "navigateForward"])
        let actions = try XCTUnwrap(contents.gesture?.actions)
        XCTAssertEqual(actions.all.map(\.action), ["missionControl", "custom::125:8650752", "moveSpaceLeft", "moveSpaceRight", "missionControl"])
        XCTAssertEqual(actions.down.label?.name, "App Exposé")
    }

    func testButtonsThatWereSet() throws {
        let slots: JSON = [
            "c80": Fixture.system("COPY"), "c82": Fixture.gestures("pan", JSON()), "c83": Fixture.key(80, [227]), "c86": Fixture.doNothing,
            "c196": Fixture.system("SLEEP"), "c416": Fixture.ring,
        ]
        let translation = try translation(slots)
        XCTAssertEqual(names(try contents(translation).bindings), [1005: "scrollDrag", 1006: "custom::123:9437184", 2416: "shortcutRing"])
        XCTAssertEqual(translation.leftOut, [
            "Forward button: “Do Nothing” has no counterpart in Scrollio", "Mode shift button: “Sleep” has no counterpart in Scrollio",
            "The contents of the Actions Ring: Scrollio did not find them on this Mac",
        ])
        XCTAssertEqual(translation.count, 3)
    }

    /// An action this version (or this macOS) does not run is left out, not stored.
    func testWhatThisVersionDoesNotRunIsLeftOut() throws {
        world.isKnown = { $0.systemShortcutName != "windowFill" }
        world.isKnownGesture = { $0 != "smartZoom" }
        let cards = Fixture.windowNavigation.merging(["click": Fixture.system("SMART_ZOOM"), "left": Fixture.key(nil, [225]), "right": Fixture.doNothing]) { $1 }
        let translation = try translation(["c83": Fixture.system("MAXIMIZE"), "c195": Fixture.gestures("custom_gesture", cards)])
        XCTAssertEqual(translation.leftOut, [
            "Back button: “Maximize” has no counterpart in Scrollio", "Gesture Left: “Keyboard Shortcut” has no counterpart in Scrollio",
            "Gesture Click: “Smart Zoom” has no counterpart in Scrollio",
        ])
        let gesture = try XCTUnwrap(contents(translation).gesture)
        XCTAssertEqual(gesture.actions.all.map(\.action), ["missionControl", "custom::125:8650752", "", "", ""])
    }

    func testAGestureButtonWithNothingToDo() throws {
        let nothing = JSON(uniqueKeysWithValues: ["up", "down", "left", "right", "click"].map { ($0, Fixture.doNothing) })
        XCTAssertEqual(try translation(["c83": Fixture.plainBack, "c195": Fixture.gestures("custom_gesture", nothing)]).leftOut, ["Gesture button: “Do Nothing” has no counterpart in Scrollio"])
        let zoom = try translation(["c83": Fixture.plainBack, "c195": Fixture.gestures("zoom_rotate", nothing)])
        XCTAssertEqual(zoom.leftOut, ["Gesture button: “Zoom and Rotate” has no counterpart in Scrollio"])
        XCTAssertTrue(zoom.settings.isEmpty)
        let drag = try translation(["c83": Fixture.plainBack, "c195": Fixture.gestures("application_navigation", [
            "left": ["id": "inner_card_an_left_application"], "right": ["id": "inner_card_an_right_application"],
        ])])
        XCTAssertEqual(try contents(drag).gesture?.actions.all.map(\.action), ["", "", "switchAppReverse", "switchApp", ""])
    }

    func testTheThumbWheel() throws {
        let known: [(String, ThumbWheelFunction)] = [
            ("osx_zoom", .zoom), ("osx_tab_navigation", .tabs), ("osx_switch_desktops", .desktops), ("osx_forward_back", .backForward),
            ("osx_swipe_pages", .backForward), ("osx_volume_control", .volume),
        ]
        for (id, function) in known {
            let translation = try translation(["c83": Fixture.plainBack, "thumb_wheel_adapter": Fixture.thumbWheel(id, "X")])
            XCTAssertEqual(try contents(translation).thumbWheel?.function, function, id)
        }
        XCTAssertEqual(OptionsPlusCard.thumbWheel(["gestureInfo": ["implementation": "CUSTOM_VOLUME_CONTROL"]]), .function(.volume))
        let brightness = try translation(["c83": Fixture.plainBack, "thumb_wheel_adapter": Fixture.thumbWheel("osx_brightness_up_down", "BRIGHTNESS_UP_DOWN")])
        XCTAssertEqual(brightness.leftOut, ["Thumb wheel: “Brightness” has no counterpart in Scrollio"])
        XCTAssertTrue(brightness.settings.isEmpty)
    }

    /// The slider of Options+ as the DPI it gives the mouse.
    func testThePointerSpeed() throws {
        func dpi(_ value: Double?, _ prefix: String, highResolution: Bool = false) throws -> Int? {
            let translation = try translation(["c83": Fixture.plainBack, "mouse_settings": Fixture.pointer(value, highResolution: highResolution)], prefix: prefix)
            return translation.settings.isEmpty ? nil : try contents(translation).logiMouse?.pointerDPI
        }
        XCTAssertEqual(try dpi(0.4, Fixture.master3), 1750)
        XCTAssertEqual(try dpi(1, Fixture.master3), 4000)
        XCTAssertEqual(try dpi(-1, Fixture.master3S), 200)
        XCTAssertEqual(try dpi(-0.3, Fixture.master3S, highResolution: true), 1000)
        XCTAssertEqual(try dpi(1, Fixture.master3S, highResolution: true), 8000)
        XCTAssertEqual(try dpi(1, Fixture.master3S), 4000)
        XCTAssertEqual(try dpi(0.4, "mx-master-2s-6b019"), 1750)
        XCTAssertEqual(try dpi(7, Fixture.master3), 4000, "no further than the slider goes")
        // The middle is what the mouse does by itself, but not with the sensor switched up.
        XCTAssertNil(try dpi(nil, Fixture.master3S))
        XCTAssertNil(try dpi(-0.00124389806, Fixture.master3))
        XCTAssertEqual(try dpi(nil, Fixture.master3S, highResolution: true), 2000)
        // A mouse whose range is not known: no guess.
        let vertical = try translation(["c83": Fixture.plainBack, "mouse_settings": Fixture.pointer(0.4)], prefix: "mx-vertical-eb020")
        XCTAssertTrue(vertical.settings.isEmpty)
        XCTAssertEqual(vertical.leftOut, ["Pointer speed: Scrollio does not know the range of this mouse, so set it under Mouse"])
        XCTAssertTrue(try translation(["c83": Fixture.plainBack, "mouse_settings": Fixture.pointer(nil)], prefix: "mx-vertical-eb020").isEmpty)
    }

    func testTheScrollWheel() throws {
        func wheel(_ smartShift: JSON, _ prefix: String = Fixture.master3) throws -> LogiWheelSettings? {
            let translation = try translation(["c83": Fixture.plainBack, "mouse_scroll_wheel_settings": Fixture.wheel(smartShift)], prefix: prefix)
            return translation.settings.isEmpty ? nil : try contents(translation).logiWheel
        }
        XCTAssertNil(try wheel(["isEnabled": true, "mode": "RATCHET", "sensitivity": 83]))
        XCTAssertNil(try wheel(["isEnabled": true, "mode": "RATCHET", "sensitivity": 26], "mx-master-2s-6b019"))
        XCTAssertEqual(try wheel(["isEnabled": true, "mode": "RATCHET", "sensitivity": 50]), LogiWheelSettings(smartShiftSensitivity: 34))
        XCTAssertEqual(try wheel(["mode": "RATCHET", "sensitivity": 50]), LogiWheelSettings(mode: .ratchet))
        XCTAssertEqual(try wheel(["isEnabled": true, "mode": "FREESPIN", "sensitivity": 83]), LogiWheelSettings(mode: .freeSpin))
        let force: JSON = ["isEnabled": true, "sensitivity": 83, "isScrollForceEnabled": true]
        XCTAssertNil(try wheel(force.merging(["scrollForce": 75]) { $1 }, "mx-master-4-2b042"))
        XCTAssertNil(try wheel(force.merging(["scrollForce": 50]) { $1 }, "mx-anywhere-3-6b025"))
        XCTAssertEqual(try wheel(force.merging(["scrollForce": 40]) { $1 }, "mx-master-4-2b042"), LogiWheelSettings(scrollForce: 40))
        // A mouse without SmartShift has the part all the same, without a sensitivity.
        XCTAssertNil(try wheel(["mode": "RATCHET"], "mx-vertical-eb020"))
    }

    // MARK: A second gesture button

    private let twoSets: JSON = [
        "c82": Fixture.gestures("media_control", Fixture.mediaControl), "c195": Fixture.gestures(nil, Fixture.windowNavigation),
    ]

    func testTheSameGesturesOnTwoButtonsAreOneSet() throws {
        let same: JSON = ["c82": Fixture.gestures(nil, Fixture.windowNavigation), "c195": Fixture.gestures("window_navigation", Fixture.windowNavigation)]
        let translation = try translation(same)
        XCTAssertEqual(names(try contents(translation).bindings), [1005: "mouseGestureNavigation", 1000: "mouseGestureNavigation"])
        XCTAssertEqual(translation.leftOut, [])
    }

    /// The gesture button's set is the one of Gestures; the second button gets its own with it.
    func testAnotherSetOnASecondButtonIsItsOwn() throws {
        let translation = try translation(twoSets)
        XCTAssertEqual(translation.leftOut, [])
        let bindings = try XCTUnwrap(translation.settings[OptionItem.Button.Bindings] as? [JSON])
        XCTAssertEqual(bindings.count, 2)
        let second = try XCTUnwrap(bindings.first { ($0["triggerEvent"] as? JSON)?["code"] as? Int == 1005 })
        XCTAssertEqual(second["systemShortcutName"] as? String, "mouseGestureNavigation")
        XCTAssertEqual(second["gestures"] as? NSDictionary, [
            "upAction": "volumeUp", "downAction": "volumeDown", "leftAction": "mediaPreviousTrack", "rightAction": "mediaNextTrack",
            "clickAction": "mediaPlayPause", "mode": "discrete", "actionsFollowHand": false,
        ])
        let first = try XCTUnwrap(bindings.first { ($0["triggerEvent"] as? JSON)?["code"] as? Int == 1000 })
        XCTAssertNil(first["gestures"], "it runs the shared set")

        // As the import reads it and the sheet lists it.
        let read = try contents(translation)
        XCTAssertEqual(names(read.bindings), [1005: "mouseGestureNavigation", 1000: "mouseGestureNavigation"])
        XCTAssertEqual(read.gesture?.actions.up.action, "missionControl", "the gesture button comes first")
        let own = try XCTUnwrap(read.bindings?.first { $0.triggerEvent.code == 1005 }?.gestures)
        XCTAssertEqual(own.actions.all.map(\.action), ["volumeUp", "volumeDown", "mediaPreviousTrack", "mediaNextTrack", "mediaPlayPause"])
        XCTAssertEqual(own.mode, .discrete)
        XCTAssertEqual(own.actionsFollowHand, false)
        let lines = SettingsFileText.gestureLines(of: read)
        XCTAssertTrue(lines.contains("Gesture with Middle button, Up: Volume Up"), "\(lines)")
        XCTAssertTrue(lines.contains("Gesture with Middle button, Click: Play/Pause"), "\(lines)")
        // Without the gesture button the first one's set is the shared one.
        let alone: JSON = ["c82": twoSets["c82"]!, "c83": Fixture.gestures(nil, Fixture.windowNavigation)]
        let withoutIt = try contents(self.translation(alone))
        XCTAssertEqual(withoutIt.gesture?.actions.up.action, "volumeUp")
        XCTAssertEqual(withoutIt.bindings?.first { $0.triggerEvent.code == 1006 }?.gestures?.actions.up.action, "missionControl")

        // An app that gives the second button something else gets a binding with a set.
        let other = Fixture.mediaControl.merging(["up": Fixture.media("MUTE")]) { $1 }
        let withApp = try self.translation(twoSets, apps: [
            ("/Applications/Notes.app", ["c82": Fixture.gestures("media_control", other), "c195": twoSets["c195"]!]),
            ("/Applications/Same.app", twoSets),
        ])
        XCTAssertEqual(withApp.leftOut, [])
        let apps = try XCTUnwrap(withApp.settings[OptionItem.Application.Applications] as? [JSON])
        XCTAssertEqual(apps.map { $0["path"] as? String }, ["/Applications/Notes.app"])
        XCTAssertNil(apps[0]["gestures"], "the app's gesture button does what it does in every app")
        let ofTheApp = try XCTUnwrap((apps[0]["buttons"] as? JSON)?["binding"] as? [JSON])
        XCTAssertEqual(ofTheApp.count, 1)
        XCTAssertEqual((ofTheApp[0]["gestures"] as? JSON)?["upAction"] as? String, "volumeMute")
        XCTAssertEqual((ofTheApp[0]["triggerEvent"] as? JSON)?["code"] as? Int, 1005)
    }

    /// A direction without a counterpart is named with the button whose set it is of.
    func testWhatAButtonsOwnGesturesLeaveOutIsNamedWithTheButton() throws {
        let media = Fixture.mediaControl.merging(["up": Fixture.system("SLEEP")]) { $1 }
        let slots: JSON = [
            "c82": Fixture.gestures("media_control", media),
            "c195": Fixture.gestures(nil, Fixture.windowNavigation.merging(["click": Fixture.system("EJECT")]) { $1 }),
        ]
        let inNotes = slots.merging([
            "c82": Fixture.gestures("media_control", Fixture.mediaControl.merging(["down": Fixture.system("EJECT")]) { $1 }),
        ]) { $1 }
        let translation = try translation(slots, apps: [("/Applications/Notes.app", inNotes), ("/Applications/Same.app", slots)])
        XCTAssertEqual(translation.leftOut, [
            "Gesture Click: “Eject” has no counterpart in Scrollio", "Gesture with Middle button, Up: “Sleep” has no counterpart in Scrollio",
            "Gesture with Middle button in Notes, Down: “Eject” has no counterpart in Scrollio",
        ])
        // The same set on two buttons says it once.
        let twice = try self.translation(["c82": slots["c195"]!, "c195": slots["c195"]!])
        XCTAssertEqual(twice.leftOut, ["Gesture Click: “Eject” has no counterpart in Scrollio"])
    }

    // MARK: Apps

    func testAnAppGetsOnlyWhatDiffers() throws {
        let general: JSON = [
            "c82": Fixture.system("SLEEP"), "c83": Fixture.system("COPY"), "c86": Fixture.forward,
            "c195": Fixture.gestures(nil, Fixture.windowNavigation), "thumb_wheel_adapter": Fixture.thumbWheel("osx_volume_control", "VOLUME_CONTROL"),
        ]
        let music = general.merging([
            "c83": Fixture.media("PREVIOUS_TRACK"), "c86": Fixture.media("NEXT_TRACK"), "c82": Fixture.middle,
            "mouse_settings": Fixture.pointer(1), "c195": Fixture.gestures("media_control", Fixture.mediaControl),
            "thumb_wheel_adapter": Fixture.thumbWheel("osx_horizontal_scroll", "HORIZONTAL_SCROLL"),
        ]) { $1 }
        let mail = general.merging(["c83": Fixture.plainBack, "c86": Fixture.doNothing]) { $1 }
        let translation = try translation(general, apps: [
            ("/System/Applications/Music.app", music), ("/Applications/Same.app", general), ("/System/Applications/Mail.app", mail),
            ("/System/Applications/Preview.app", general.merging(["c83": Fixture.back]) { $1 }),
        ])
        let contents = try contents(translation)
        XCTAssertNil(contents.logiMouse, "the pointer has one speed for every app")
        let apps = Dictionary(uniqueKeysWithValues: (contents.applications ?? []).map { (SettingsFileText.name(of: $0), $0) })
        XCTAssertEqual(Set(apps.keys), ["Music", "Mail", "Preview"])
        // The middle button does by itself what it does there, and nothing of it came over.
        XCTAssertEqual(names(apps["Music"]?.buttons?.binding), [1006: "mediaPreviousTrack", 1007: "mediaNextTrack"])
        XCTAssertEqual(apps["Music"]?.gestures?.inherit, false)
        XCTAssertEqual(apps["Music"]?.gestures?.actions.all.map(\.action), ["volumeUp", "volumeDown", "mediaPreviousTrack", "mediaNextTrack", "mediaPlayPause"])
        XCTAssertEqual(apps["Music"]?.ownThumbWheelFunction, .scroll, "in other apps it is Volume")
        XCTAssertEqual(apps["Music"]?.inherit, true)
        // Copy came over for every app; in Mail the button goes back by itself: "Default".
        XCTAssertEqual(names(apps["Mail"]?.buttons?.binding), [1006: ""])
        XCTAssertNil(apps["Mail"]?.gestures)
        // Options+ sends its swipe there.
        XCTAssertEqual(names(apps["Preview"]?.buttons?.binding), [1006: "navigateBack"])
        XCTAssertEqual(translation.leftOut, ["Middle button: “Sleep” has no counterpart in Scrollio", "Forward button in Mail: “Do Nothing” has no counterpart in Scrollio"])
    }

    func testAnAppThatIsNotOnThisMacIsNamed() throws {
        world.appExists = { $0 != "/Applications/WezTerm.app" }
        let translation = try translation(["c83": Fixture.plainBack], apps: [
            ("/Applications/WezTerm.app", ["c83": Fixture.ring]), ("/Applications/Same.app", ["c83": Fixture.plainBack]), ("", ["c83": Fixture.key(4)]),
        ])
        XCTAssertTrue(translation.settings.isEmpty)
        XCTAssertEqual(translation.leftOut, ["WezTerm: not on this Mac"], "and nothing about its ring")
    }

    func testAnAppWhoseGestureButtonDoesSomethingElse() throws {
        let general: JSON = ["c82": Fixture.gestures(nil, Fixture.windowNavigation), "c195": Fixture.gestures(nil, Fixture.windowNavigation)]
        let translation = try translation(general, apps: [
            ("/Applications/One.app", ["c195": Fixture.system("COPY")]),
            ("/Applications/Two.app", ["c195": Fixture.gestures("media_control", Fixture.mediaControl)]),
        ])
        let apps = Dictionary(uniqueKeysWithValues: try XCTUnwrap(contents(translation).applications).map { (SettingsFileText.name(of: $0), $0) })
        XCTAssertEqual(names(apps["One"]?.buttons?.binding), [1000: "copy"])
        XCTAssertNil(apps["One"]?.gestures, "the middle button goes on with the shared set")
        XCTAssertEqual(apps["Two"]?.gestures?.actions.up.action, "volumeUp", "the gesture button runs the app's set by itself")
        // The middle button does there what it does in every app: with a set of its own, or it
        // would run the app's.
        XCTAssertEqual(names(apps["Two"]?.buttons?.binding), [1005: "mouseGestureNavigation"])
        XCTAssertEqual(apps["Two"]?.buttons?.binding.first?.gestures?.actions.up.action, "missionControl")
        XCTAssertEqual(translation.leftOut, [])
    }
}

// MARK: - Into the settings of this Mac

/// Settings of a test's own: an `Options` over a store in a temporary folder, and a center
/// whose backups go to another one.
private final class OwnSettings {
    let options = Options()
    let center = SettingsFileCenter()
    private let store: TestDefaults
    private(set) var logLines: [String] = []

    init(for test: XCTestCase) throws {
        store = TestDefaults.makeStore(for: test)
        let options = self.options
        options.defaults = store.defaults
        center.options = { options }
        center.backups = SettingsBackups(directory: try temporaryFolder(for: test))
        center.afterImport = {}
        center.log = { [weak self] in self?.logLines.append($0) }
        center.optionsPlusRuns = { false }
        center.optionsPlusWorld.appExists = { _ in true }
        center.optionsPlusWorld.targetExists = { _ in true }
        options.readOptions()
    }

    /// "settings" of an export.
    func settings() throws -> NSDictionary {
        let file = try SettingsFile.export(from: options, bundleInfo: [:]).get()
        return try XCTUnwrap((JSONSerialization.jsonObject(with: file) as? JSON)?["settings"] as? NSDictionary)
    }

    func bring(_ slots: JSON, prefix: String = Fixture.master3, apps: [Fixture.App] = []) throws {
        let preview = try center.previewOptionsPlus(Fixture.document([prefix: slots], apps: apps), mouse: nil).get()
        _ = try center.importSettings(preview.merged).get()
    }

    func take(_ settings: String) throws {
        let file = Data((#"{"format":"scrollio-settings","formatVersion":1,"settings":{"# + settings + "}}").utf8)
        _ = try center.importSettings(SettingsFile.read(file).get()).get()
    }
}

final class OptionsPlusMergeTests: XCTestCase {

    private var statusItem: ((Bool) -> Void)!

    override func setUp() {
        super.setUp()
        statusItem = StatusItemManager.setStatusItemVisible
        StatusItemManager.setStatusItemVisible = { _ in }
    }

    override func tearDown() {
        StatusItemManager.setStatusItemVisible = statusItem
        super.tearDown()
    }

    private func binding(_ id: Int, _ trigger: String, _ action: String) -> String {
        return #"{"id":"00000000-0000-0000-0000-00000000000\#(id)","triggerEvent":{\#(trigger),"modifiers":0},"systemShortcutName":"\#(action)","isEnabled":true,"createdAt":\#(id)}"#
    }

    /// "Restore…" of the newest kept settings, as a click in General does it.
    private func restore(_ own: OwnSettings) throws {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesGeneralViewController.self))
        let pane = try XCTUnwrap(storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.general) as? PreferencesGeneralViewController)
        pane.settingsFiles = own.center
        var sheet: SettingsImportSheetViewController?
        pane.presentSettingsSheet = { shown, _ in sheet = shown }
        pane.dismissSettingsSheet = { _ in }
        pane.showNotice = { _, _ in }
        _ = pane.view
        let item = NSMenuItem()
        item.representedObject = try XCTUnwrap(own.center.latestBackup()).url
        pane.restoreBackupChosen(item)
        try XCTUnwrap(sheet).importClicked(nil)
        XCTAssertNil(pane.settingsSheet, "imported")
    }

    /// The settings of somebody who set Scrollio up before.
    private func own() throws -> OwnSettings {
        let own = try OwnSettings(for: self)
        let bindings = [
            binding(1, #""type":"keyboard","code":96"#, "copy"), binding(2, #""type":"mouse","code":3"#, "paste"),
            binding(3, #""type":"mousePress","code":1006,"pressKind":"doubleClick""#, "undo"),
            binding(4, #""type":"mousePress","code":3,"pressKind":"hold""#, "redo"), binding(5, #""type":"mouse","code":5"#, "cut"),
            binding(6, #""type":"mouse","code":1006"#, "find"),
        ].joined(separator: ",")
        let safari = #"{"path":"/Applications/Safari.app","bundleID":"com.apple.Safari","inherit":false,"#
            + #""scroll":{"deadZone":1,"duration":3.69,"reverse":true,"reverseHorizontal":true,"reverseVertical":true,"smooth":true,"#
            + #""smoothHorizontal":true,"smoothSimTrackpad":false,"smoothVertical":true,"speed":2.5,"step":33.6},"#
            + #""ring":{"inherit":false,"places":[{"action":"copy"}]},"buttons":{"binding":["# + binding(7, #""type":"mouse","code":5"#, "selectAll") + "]}}"
        try own.take(#""buttonBindings":[\#(bindings)],"applications":[\#(safari)],"allowlist":true,"#
            + #""mouseGestureSettings":{"upAction":"copy","trackingSpeed":2,"freezePointer":false},"#
            + #""thumbWheelSettings":{"function":"zoom","speed":2,"swapsDirection":true},"logiMouseSettings":{"hapticsOn":false,"pointerDPI":800},"#
            + #""logiWheelSettings":{"mode":"ratchet","highResolution":true},"speed":3"#)
        return own
    }

    func testWhatWasSetUpBeforeStays() throws {
        let own = try own()
        try own.bring([
            "c83": Fixture.key(80, [227]), "c195": Fixture.gestures(nil, Fixture.windowNavigation.merging(["up": Fixture.media("MUTE")]) { $1 }),
            "thumb_wheel_adapter": Fixture.thumbWheel("osx_volume_control", "X"), "mouse_settings": Fixture.pointer(0.4),
            "mouse_scroll_wheel_settings": Fixture.wheel(["isEnabled": true, "sensitivity": 50, "mode": "RATCHET"]),
        ], apps: [
            .init(path: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app", slots: [Fixture.master3: [
                "c83": Fixture.system("COPY"), "c86": Fixture.system("PASTE"),
            ]]),
            .init(path: "/Applications/VLC.app", bundleID: "org.videolan.vlc", slots: [Fixture.master3: ["c83": Fixture.media("NEXT_TRACK")]]),
        ])
        let options = own.options
        // The Back button is replaced once, where it stood, whichever of its two codes it was
        // stored under; its Double Click and its Hold, the key and button 5 stay.
        XCTAssertEqual(options.buttons.binding.map(\.systemShortcutName), ["copy", "custom::123:9437184", "undo", "redo", "cut", "mouseGestureNavigation"])
        XCTAssertEqual(options.buttons.binding[1].triggerEvent.code, 1006)
        XCTAssertEqual(options.gesture.actions.up.action, "volumeMute")
        XCTAssertEqual(options.gesture.actions.down.label?.name, "App Exposé")
        XCTAssertEqual(options.gesture.trackingSpeed, 2)
        XCTAssertFalse(options.gesture.freezePointer)
        // One speed for every function stays every function's.
        XCTAssertEqual(options.thumbWheel.function, .volume)
        XCTAssertEqual(ThumbWheelFunction.allCases.map { options.thumbWheel.speeds[$0] }, Array(repeating: 2, count: 6))
        XCTAssertTrue(ThumbWheelFunction.allCases.allSatisfy { options.thumbWheel.reverses[$0] })
        XCTAssertEqual(options.logiMouse, LogiMouseSettings(pointerDPI: 1750, hapticsOn: false))
        XCTAssertEqual(options.logiWheel, LogiWheelSettings(mode: .ratchet, smartShiftSensitivity: 34, highResolution: true))
        XCTAssertFalse(options.logiMouseManaged, "the switch is the user's")
        XCTAssertEqual(options.scroll.speed, 3)

        XCTAssertTrue(options.application.allowlist)
        XCTAssertEqual(options.application.applications.count, 2)
        let safari = try XCTUnwrap(options.application.applications.get(by: "/Applications/Safari.app"), "found by its file name")
        XCTAssertEqual(safari.bundleID, "com.apple.Safari")
        XCTAssertFalse(safari.inherit)
        XCTAssertEqual(safari.scroll.speed, 2.5)
        XCTAssertEqual(safari.ring?.places.first?.action, "copy")
        XCTAssertEqual(safari.buttons?.binding.map(\.systemShortcutName), ["selectAll", "copy", "paste"])
        let vlc = try XCTUnwrap(options.application.applications.get(by: "/Applications/VLC.app"))
        XCTAssertEqual(vlc.scrollingChoice, .leftToMacOS, "scrolling is changed only in the apps that were listed")
        XCTAssertEqual(vlc.bundleID, "org.videolan.vlc")
    }

    /// Two apps of one file name are told apart by their identifiers.
    func testAnotherAppOfTheSameFileNameIsNotTouched() throws {
        let own = try own()
        try own.bring(["c83": Fixture.back], apps: [
            .init(path: "/Users/someone/Safari.app", bundleID: "com.example.other", slots: [Fixture.master3: ["c83": Fixture.key(4)]]),
        ])
        XCTAssertEqual(own.options.application.applications.count, 2)
        XCTAssertEqual(own.options.application.applications.get(by: "/Applications/Safari.app")?.buttons?.binding.count, 1)
    }

    func testBringingTheSameTwiceChangesNothingMore() throws {
        let own = try own()
        let slots: JSON = [
            "c82": Fixture.key(4), "c83": Fixture.system("COPY"), "c195": Fixture.gestures("media_control", Fixture.mediaControl),
            "thumb_wheel_adapter": Fixture.thumbWheel("osx_zoom", "X"), "mouse_settings": Fixture.pointer(0.4),
        ]
        let app = Fixture.App(path: "/Applications/VLC.app", slots: [Fixture.master3: ["c83": Fixture.system("PASTE"), "c195": Fixture.gestures(nil, Fixture.windowNavigation)]])
        try own.bring(slots, apps: [app])
        let once = try own.settings()
        try own.bring(slots, apps: [app])
        XCTAssertEqual(try own.settings(), once)
    }

    /// A second gesture button's own set arrives with its button, and takes the place of the
    /// one the button had here; another button's own set stays.
    func testAButtonsOwnGesturesComeOver() throws {
        let own = try OwnSettings(for: self)
        func gesture(_ id: Int, _ code: Int, _ up: String) -> String {
            return #"{"id":"00000000-0000-0000-0000-00000000000\#(id)","triggerEvent":{"type":"mouse","code":\#(code),"modifiers":0},"#
                + #""systemShortcutName":"mouseGestureNavigation","isEnabled":true,"createdAt":\#(id),"gestures":{"upAction":"\#(up)","mode":"interactive"}}"#
        }
        try own.take(#""buttonBindings":[\#([gesture(1, 1005, "copy"), gesture(2, 1000, "paste"), gesture(3, 5, "cut")].joined(separator: ","))]"#)
        // (What Options+ does by itself with the gesture button leaves that button's set alone,
        // and the shared one.)
        let shared = own.options.gesture
        try own.bring(["c82": Fixture.gestures("media_control", Fixture.mediaControl), "c195": Fixture.gestures(nil, Fixture.windowNavigation)])
        XCTAssertEqual(own.options.buttons.binding.map { $0.gestures?.actions.up.action }, ["volumeUp", "paste", "cut"])
        XCTAssertEqual(own.options.gesture, shared)

        let slots: JSON = [
            "c82": Fixture.gestures("media_control", Fixture.mediaControl),
            "c195": Fixture.gestures(nil, Fixture.windowNavigation.merging(["down": Fixture.media("MUTE")]) { $1 }),
        ]
        try own.bring(slots)
        let bindings = own.options.buttons.binding
        XCTAssertEqual(bindings.map(\.triggerEvent.code), [1005, 1000, 5])
        XCTAssertEqual(bindings.map { $0.gestures?.actions.up.action }, ["volumeUp", nil, "cut"])
        XCTAssertEqual(bindings.map { $0.gestures?.mode }, [.discrete, nil, .interactive])
        XCTAssertEqual(own.options.gesture.actions.up.action, "missionControl")
        let once = try own.settings()
        try own.bring(slots)
        XCTAssertEqual(try own.settings(), once, "a second import changes nothing more")
    }

    /// "Restore…" gives back exactly what was there.
    func testTheSettingsFromBeforeComeBack() throws {
        let own = try own()
        let before = try own.settings()
        try own.bring(["c83": Fixture.system("COPY"), "c195": Fixture.gestures("media_control", Fixture.mediaControl)])
        XCTAssertNotEqual(try own.settings(), before)
        let backup = try XCTUnwrap(own.center.latestBackup())
        _ = try own.center.importSettings(own.center.read(backup.url, from: .thisMac).get()).get()
        XCTAssertEqual(try own.settings(), before)
    }

    /// "Follow the hand" moves the desktops with Left and Right, whatever is set for them: a set
    /// with other actions there would never run them. And moving left runs Left.
    func testTheModeOfTheGesturesFitsTheActions() throws {
        func mode(_ cards: JSON, before: String = #""mode":"interactive","actionsFollowHand":true"#) throws -> MouseGestureSettings {
            let own = try OwnSettings(for: self)
            try own.take(#""mouseGestureSettings":{\#(before)}"#)
            try own.bring(["c83": Fixture.back, "c195": Fixture.gestures("custom_gesture", cards)])
            return own.options.gesture
        }
        let chosen = Fixture.windowNavigation.merging(["click": Fixture.media("MUTE")]) { $1 }
        XCTAssertEqual(try mode(chosen).mode, .interactive, "Left and Right move the desktops: nothing is lost")
        XCTAssertEqual(try mode(chosen).actions.click.action, "volumeMute")
        let media = try mode(Fixture.mediaControl)
        XCTAssertEqual(media.mode, .discrete)
        XCTAssertTrue(media.actionsFollowHand, "kept for the day the mode comes back")
        let swapped = Fixture.windowNavigation.merging(["left": Fixture.windowNavigation["right"]!, "right": Fixture.windowNavigation["left"]!]) { $1 }
        XCTAssertEqual(try mode(swapped).mode, .discrete)
        XCTAssertEqual(try mode(Fixture.windowNavigation.merging(["left": Fixture.doNothing]) { $1 }).mode, .discrete)
        XCTAssertFalse(try mode(Fixture.mediaControl, before: #""invertHorizontal":true"#).invertHorizontal)
    }

    /// The same for the gestures of one app: with no mode of its own it runs the general one.
    func testTheModeOfAnAppsGesturesFitsTheActions() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""mouseGestureSettings":{"mode":"interactive"},"applications":[{"path":"/Applications/Own.app","gestures":{"inherit":true,"mode":"interactive","trackingSpeed":3,"invertHorizontal":true}}]"#)
        let media = [Fixture.master3: ["c195": Fixture.gestures("media_control", Fixture.mediaControl)] as JSON]
        try own.bring(["c83": Fixture.back, "c195": Fixture.gestures(nil, Fixture.windowNavigation)], apps: [
            .init(path: "/Applications/New.app", slots: media), .init(path: "/Applications/Own.app", slots: media),
        ])
        XCTAssertEqual(own.options.gesture.mode, .interactive)
        let applications = own.options.application.applications
        XCTAssertEqual(applications.get(by: "/Applications/New.app")?.gestures?.mode, .discrete)
        let gestures = try XCTUnwrap(applications.get(by: "/Applications/Own.app")?.gestures)
        XCTAssertEqual(gestures.mode, .discrete)
        XCTAssertFalse(gestures.inherit, "the app's own gestures are in use")
        XCTAssertFalse(gestures.invertHorizontal)
        XCTAssertEqual(gestures.trackingSpeed, 3)
    }

    /// A value of a later version inside a group that is touched is not lost on the way.
    func testNamesTheImportDoesNotKnowArePassedOn() {
        let merged = OptionsPlusTranslation.merged(
            [OptionItem.MouseWheel.Settings: ["mode": "freeSpin"], OptionItem.Gesture.Settings: ["upAction": "copy"],
             OptionItem.ThumbWheel.Settings: ["function": "tabs"]],
            into: [OptionItem.MouseWheel.Settings: ["newValue": true, "scrollForce": 40] as JSON, OptionItem.Gesture.Settings: ["newValue": 1],
                   OptionItem.ThumbWheel.Settings: ["function": "zoom", "newValue": 1] as JSON, OptionItem.Scroll.Speed: 3]
        )
        XCTAssertEqual(merged[OptionItem.MouseWheel.Settings] as? NSDictionary, ["newValue": true, "scrollForce": 40, "mode": "freeSpin"])
        XCTAssertEqual((merged[OptionItem.Gesture.Settings] as? JSON)?["newValue"] as? Int, 1)
        XCTAssertEqual((merged[OptionItem.ThumbWheel.Settings] as? JSON)?["newValue"] as? Int, 1)
        XCTAssertEqual((merged[OptionItem.ThumbWheel.Settings] as? JSON)?["function"] as? String, "tabs")
        XCTAssertNil(merged[OptionItem.Scroll.Speed], "a group nothing comes for is not in it: the import leaves it alone")
    }

    // MARK: What Options+ does by itself

    private static let ownGestures = #""mouseGestureSettings":{"upAction":"copy","downAction":"selectAll","leftAction":"undo","rightAction":"redo","#
        + #""clickAction":"paste","mode":"interactive","invertHorizontal":true}"#

    /// The gestures Options+ gives the gesture button by itself are nobody's choice: they do
    /// not take the place of gestures that were set up here. The button runs these.
    func testTheFactoryGesturesDoNotReplaceTheOnesSetUpHere() throws {
        let own = try OwnSettings(for: self)
        try own.take(Self.ownGestures + #","buttonBindings":["# + binding(1, #""type":"mouse","code":5"#, "mouseGestureNavigation") + "]")
        let before = own.options.gesture
        try own.bring(Fixture.untouched.merging(["c83": Fixture.system("LOCK"), "c195": Fixture.gestures(nil, Fixture.windowNavigation)]) { $1 })
        XCTAssertEqual(own.options.gesture, before)
        let bindings = own.options.buttons.binding
        XCTAssertEqual(bindings.map(\.triggerEvent.code), [5, 1006, 1007, 1000])
        XCTAssertEqual(bindings.map(\.systemShortcutName), ["mouseGestureNavigation", "lockScreen", "navigateForward", "mouseGestureNavigation"])
        XCTAssertNil(bindings[3].gestures)
    }

    /// Where another button was given Options+'s gestures, it keeps them as its own; an action
    /// the gesture button has here stays; and a set somebody changed does replace.
    func testWhatWasChosenInOptionsPlusReplacesWhatIsHere() throws {
        func bring(_ slots: JSON, here: String = "") throws -> (gesture: MouseGestureSettings, bindings: [UInt16: ButtonBinding]) {
            let own = try OwnSettings(for: self)
            try own.take(Self.ownGestures + here)
            try own.bring(slots)
            return (own.options.gesture, Dictionary(uniqueKeysWithValues: own.options.buttons.binding.map { ($0.identity.code, $0) }))
        }
        let factory = Fixture.gestures(nil, Fixture.windowNavigation)
        let middle = try bring(["c82": factory])
        XCTAssertEqual(middle.gesture.actions.up.action, "copy")
        XCTAssertEqual(middle.bindings[1005]?.gestures?.actions, OptionsPlusCard.factoryGestures)
        XCTAssertEqual(middle.bindings[1005]?.gestures?.mode, .discrete)
        let taken = try bring(["c82": Fixture.system("LOCK"), "c195": factory], here: #","buttonBindings":[\#(binding(1, #""type":"mouse","code":1000"#, "find"))]"#)
        XCTAssertEqual(taken.bindings[1000]?.systemShortcutName, "find")
        XCTAssertEqual(taken.gesture.actions.up.action, "copy")
        let changed = try bring(["c83": Fixture.plainBack, "c195": Fixture.gestures(nil, Fixture.windowNavigation.merging(["up": Fixture.media("MUTE")]) { $1 })])
        XCTAssertEqual(changed.gesture.actions.all.map(\.action), ["volumeMute", "custom::125:8650752", "moveSpaceLeft", "moveSpaceRight", "missionControl"])
        XCTAssertFalse(changed.gesture.invertHorizontal)

        // The gestures Scrollio starts with are nobody's either: they become Options+'s.
        let own = try OwnSettings(for: self)
        try own.take(#""buttonBindings":[\#(binding(1, #""type":"mouse","code":1000"#, "mouseGestureNavigation"))]"#)
        try own.bring(["c83": Fixture.plainBack, "c195": factory])
        XCTAssertEqual(own.options.gesture.actions, OptionsPlusCard.factoryGestures)
        XCTAssertEqual(own.options.buttons.binding.count, 1)
    }

    /// The same inside one app: its own action on Back and its own gestures stay, where
    /// Options+ only has its own there.
    func testWhatOptionsPlusDoesByItselfLeavesAnAppsOwnAlone() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""applications":[{"path":"/Applications/Own.app","gestures":{"inherit":false,"upAction":"paste"},"buttons":{"binding":["#
            + binding(1, #""type":"mouse","code":3"#, "undo") + "]}}]")
        let general: JSON = [
            "c83": Fixture.system("COPY"), "c195": Fixture.gestures("media_control", Fixture.mediaControl),
        ]
        let factory: JSON = ["c83": Fixture.back, "c195": Fixture.gestures(nil, Fixture.windowNavigation)]
        try own.bring(general, apps: [
            .init(path: "/Applications/Own.app", slots: [Fixture.master3: factory]), .init(path: "/Applications/New.app", slots: [Fixture.master3: factory]),
        ])
        let applications = own.options.application.applications
        let kept = try XCTUnwrap(applications.get(by: "/Applications/Own.app"))
        XCTAssertEqual(kept.ownGestures?.actions.up.action, "paste")
        XCTAssertEqual(kept.ownButtonBindings.map(\.systemShortcutName), ["undo", "mouseGestureNavigation"])
        XCTAssertEqual(kept.ownButtonBindings.last?.gestures?.actions, OptionsPlusCard.factoryGestures, "the gesture button does there what it did")
        let new = try XCTUnwrap(applications.get(by: "/Applications/New.app"))
        XCTAssertEqual(new.ownGestures?.actions, OptionsPlusCard.factoryGestures)
        XCTAssertEqual(new.ownButtonBindings.map(\.systemShortcutName), ["navigateBack"])
    }

    /// An app's own gestures are no concern of an import that brings only a button for it.
    func testAnAppsOwnGesturesStayWhenOnlyItsButtonsDiffer() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""applications":[{"path":"/Applications/Own.app","gestures":{"inherit":false,"upAction":"paste"}}]"#)
        let general: JSON = ["c83": Fixture.plainBack, "c195": Fixture.gestures("media_control", Fixture.mediaControl)]
        try own.bring(general, apps: [
            .init(path: "/Applications/Own.app", slots: [Fixture.master3: general.merging(["c83": Fixture.system("COPY")]) { $1 }]),
        ])
        let kept = try XCTUnwrap(own.options.application.applications.get(by: "/Applications/Own.app"))
        XCTAssertEqual(kept.ownGestures?.actions.up.action, "paste")
        XCTAssertEqual(kept.ownButtonBindings.map(\.systemShortcutName), ["copy"])
        XCTAssertEqual(own.options.gesture.actions.up.action, "volumeUp")
    }

    /// Back and Forward on their own buttons are a swipe that only Options+ sends. Without it
    /// they are ordinary mouse buttons, which Safari ignores: so they come over as actions,
    /// but not in the place of an action that is here.
    func testBackAndForwardComeOverUnlessTheirButtonHasAnActionHere() throws {
        func bindings(_ slots: JSON, here: [String] = []) throws -> [UInt16: String] {
            let own = try OwnSettings(for: self)
            if !here.isEmpty { try own.take(#""buttonBindings":["# + here.joined(separator: ",") + "]") }
            try own.bring(slots.merging(["c82": Fixture.system("LOCK")]) { $1 })
            return Dictionary(uniqueKeysWithValues: own.options.buttons.binding.map { ($0.identity.code, $0.systemShortcutName) })
        }
        XCTAssertEqual(try bindings(Fixture.untouched), [1005: "lockScreen", 1006: "navigateBack", 1007: "navigateForward"])
        XCTAssertEqual(
            try bindings(Fixture.untouched, here: [binding(1, #""type":"mouse","code":3"#, "find"), binding(2, #""type":"mouse","code":1007"#, "")]),
            [1005: "lockScreen", 1006: "find", 1007: "navigateForward"], "an action stays; Default is none"
        )
        // The plain buttons 4 and 5: the mouse does that by itself.
        let plain: JSON = ["c83": Fixture.mouse("BUTTON", 4), "c86": Fixture.mouse("BUTTON", 5)]
        XCTAssertEqual(try bindings(plain), [1005: "lockScreen"])
    }

    // MARK: What stays

    /// What this version does not know was stored by a newer one: an import adds to the
    /// settings and leaves it as it is, and so does "Restore…".
    func testEntriesOfANewerVersionSurviveTheImportAndTheWayBack() throws {
        let own = try OwnSettings(for: self)
        let unreadable = #"{"future":"binding","triggerEvent":7}"#
        let laterApp = #"{"path":"/Applications/Later.app","inherit":true,"scroll":{"glide":"later"},"future":[1,2]}"#
        let notes = #"{"path":"/Applications/Notes.app","inherit":true,"thumbWheel":{"function":"teleport"},"#
            + #""buttons":{"binding":["# + binding(3, #""type":"mouse","code":9"#, "appFutureAction") + "," + unreadable + "]}}"
        own.options.defaults.set("optionsExist", forKey: "optionsExist")
        own.options.defaults.set(
            Data(("[" + binding(1, #""type":"mouse","code":9"#, "futureAction") + "," + unreadable + "]").utf8), forKey: "buttonBindings"
        )
        own.options.defaults.set(Data("[\(notes),\(laterApp)]".utf8), forKey: "applications")
        own.options.defaults.set(Data(#"{"upAction":"futureGesture"}"#.utf8), forKey: "mouseGestureSettings")
        own.options.readOptions()
        func stored() throws -> String {
            let settings = try own.settings()
            return String(decoding: try JSONSerialization.data(withJSONObject: settings, options: [.sortedKeys]), as: UTF8.self)
        }
        let before = try own.settings()
        let slots: JSON = ["c83": Fixture.system("LOCK"), "c195": Fixture.gestures(nil, Fixture.windowNavigation)]
        let copy = [Fixture.master3: ["c83": Fixture.system("COPY")] as JSON]
        let apps = [Fixture.App(path: "/Applications/VLC.app", slots: copy), Fixture.App(path: "/Applications/Later.app", slots: copy)]
        let preview = try own.center.previewOptionsPlus(Fixture.document([Fixture.master3: slots], apps: apps), mouse: nil).get()
        XCTAssertEqual(preview.leftOut, ["Later: its settings on this Mac are from a newer version of Scrollio"])
        let sheet = SettingsImportSheetViewController(content: .optionsPlus(preview))
        _ = sheet.view
        XCTAssertNil(sheet.unreadableLabel, "nothing of what comes over is left out")
        _ = try own.center.importSettings(preview.merged).get()
        for name in ["futureAction", #""future":"binding""#, "teleport", "appFutureAction", #""glide":"later""#, "futureGesture", "lockScreen", "VLC.app"] {
            XCTAssertTrue(try stored().contains(name), name)
        }
        XCTAssertEqual(try stored().components(separatedBy: #""future":"binding""#).count, 3, "of Buttons and of the app")
        XCTAssertEqual(own.options.buttons.binding.map(\.systemShortcutName), ["futureAction", "lockScreen", "mouseGestureNavigation"])
        try restore(own)
        XCTAssertEqual(try own.settings(), before)
    }

    /// With "Change scrolling only in these apps" on, a new app on the list would be scrolled
    /// by Scrollio from then on. Its buttons come over; its scrolling stays with macOS.
    func testAnAppTheImportAddsGoesOnScrollingAsBefore() throws {
        func applications(_ allowlist: Bool) throws -> EnhanceArray<Application> {
            let own = try OwnSettings(for: self)
            try own.take(#""allowlist":\#(allowlist),"applications":[{"path":"/Applications/Notes.app"}],"speed":3"#)
            let copy = [Fixture.master3: ["c83": Fixture.system("COPY")] as JSON]
            try own.bring(["c82": Fixture.system("LOCK")], apps: [
                .init(path: "/Applications/VLC.app", slots: copy), .init(path: "/Applications/Notes.app", slots: copy),
            ])
            XCTAssertEqual(own.options.application.allowlist, allowlist)
            return own.options.application.applications
        }
        let limited = try applications(true)
        let added = try XCTUnwrap(limited.get(by: "/Applications/VLC.app"))
        XCTAssertEqual(added.scrollingChoice, .leftToMacOS)
        XCTAssertFalse(ScrollCore.zoomActs(in: added, onlyListedApps: true), "the Zoom key did nothing there either")
        XCTAssertEqual(added.scroll.speed, 3, "for the day it gets settings of its own")
        XCTAssertNil(added.scroll.thumbWheel, "the thumb wheel goes by Scrolling, as before")
        XCTAssertEqual(added.buttons?.binding.count, 1)
        XCTAssertEqual(limited.get(by: "/Applications/Notes.app")?.scrollingChoice, .sameAsScrolling, "it was on the list")
        XCTAssertEqual(try applications(false).get(by: "/Applications/VLC.app")?.scrollingChoice, .sameAsScrolling)
    }

    // MARK: The preview

    func testThePreviewStartsWithTheMouseThatBringsTheMost() throws {
        let own = try OwnSettings(for: self)
        let document = try Fixture.document([
            Fixture.master3: ["c83": Fixture.key(4)], Fixture.master3S: ["c83": Fixture.key(4), "c86": Fixture.key(5)],
            "mx-anywhere-3-6b025": ["c83": Fixture.plainBack, "c86": Fixture.plainForward],
        ])
        let first = try own.center.previewOptionsPlus(document, mouse: nil).get()
        XCTAssertEqual(first.mice.map(\.name), ["MX Master 3", "MX Master 3S"], "not one with nothing to bring")
        XCTAssertEqual(first.selected, 1)
        XCTAssertEqual(first.brought.bindings?.count, 2)
        XCTAssertFalse(first.mouseIsManaged)
        let other = try own.center.previewOptionsPlus(document, mouse: 0).get()
        XCTAssertEqual(other.selected, 0)
        XCTAssertEqual(other.brought.bindings?.count, 1)
        XCTAssertEqual(own.logLines, ["Logi Options+: read (2 mice, 0 apps, 0 rings; 2 settings, 0 left out)"])
        XCTAssertTrue(own.options.buttons.binding.isEmpty, "nothing is changed by looking")
    }

    /// What Options+ does by itself does not count for that: a mouse somebody set up comes
    /// before one that only has more of Options+'s own.
    func testAMouseThatWasSetUpComesFirst() throws {
        let own = try OwnSettings(for: self)
        let factory = Fixture.untouched.merging(["c195": Fixture.gestures(nil, Fixture.windowNavigation)]) { $1 }
        let document = try Fixture.document([
            Fixture.master3: factory, Fixture.master3S: factory, "mx-anywhere-3-6b025": ["c82": Fixture.key(4), "c83": Fixture.plainBack],
        ])
        let preview = try own.center.previewOptionsPlus(document, mouse: nil).get()
        XCTAssertEqual(preview.mice.map(\.name), ["MX Anywhere 3", "MX Master 3", "MX Master 3S"])
        XCTAssertEqual(preview.selected, 0)
        let untouched = try own.center.previewOptionsPlus(Fixture.document([Fixture.master3: factory, Fixture.master3S: factory]), mouse: nil).get()
        XCTAssertEqual(untouched.selected, 0, "the first of equals")
    }

    func testNothingToBring() throws {
        let own = try OwnSettings(for: self)
        func problem(_ slots: [String: JSON]) throws -> OptionsPlusProblem? {
            guard case .failure(let problem) = own.center.previewOptionsPlus(try Fixture.document(slots), mouse: nil) else { return nil }
            return problem
        }
        XCTAssertEqual(try problem([:]), .nothingToBring, "no mouse")
        XCTAssertEqual(try problem([Fixture.master3: ["c83": Fixture.plainBack, "c86": Fixture.plainForward]]), .nothingToBring)
        XCTAssertNil(try problem([Fixture.master3: ["c83": Fixture.doNothing]]), "something to say")
        XCTAssertNil(try problem([Fixture.master3: Fixture.untouched]), "Back and Forward")
        try own.take(#""buttonBindings":[\#(binding(1, #""type":"mouse","code":1006"#, "copy")),\#(binding(2, #""type":"mouse","code":4"#, "paste"))]"#)
        XCTAssertEqual(try problem([Fixture.master3: Fixture.untouched]), .nothingToBring, "both buttons have an action here")
        let said = try own.center.previewOptionsPlus(Fixture.document([Fixture.master3: ["c83": Fixture.doNothing]]), mouse: nil).get()
        XCTAssertFalse(said.bringsSomething)
        XCTAssertEqual(said.leftOut, ["Back button: “Do Nothing” has no counterpart in Scrollio"])
    }

    func testTheLogNamesNoAppNoPathAndNoAddress() throws {
        let own = try OwnSettings(for: self)
        let page = Fixture.card("osx_open_web_page", "OPEN_WEB_PAGE", ["type": "OPEN_WEB_PAGE", "openWebPage": ["url": "https://secret.example"]])
        try own.bring(["c83": page], apps: [.init(path: "/Applications/Secret.app", slots: [Fixture.master3: ["c83": Fixture.key(4)]])])
        for problem in [OptionsPlusProblem.notFound, .cannotRead("/Users/secret"), .notUnderstood, .nothingToBring] {
            own.center.noteOptionsPlus(problem)
        }
        XCTAssertEqual(own.logLines.count, 6)
        for line in own.logLines { XCTAssertNil(line.range(of: "secret", options: .caseInsensitive), line) }
    }
}

/// For the tests of the Welcome Guide, which imports the same way: settings of a test's own
/// and a document of Options+ that brings something.
enum OptionsPlusSample {

    static func own(for test: XCTestCase) throws -> (options: Options, center: SettingsFileCenter) {
        let own = try OwnSettings(for: test)
        return (own.options, own.center)
    }

    /// Copy on the back button, and a pointer speed.
    static func document() throws -> OptionsPlusDocument {
        return try Fixture.document([Fixture.master3S: ["c83": Fixture.system("COPY"), "mouse_settings": Fixture.pointer(0.4)]])
    }
}

// MARK: - The row and the sheet

final class OptionsPlusPaneTests: XCTestCase {

    private var statusItem: ((Bool) -> Void)!

    override func setUp() {
        super.setUp()
        statusItem = StatusItemManager.setStatusItemVisible
        StatusItemManager.setStatusItemVisible = { _ in }
    }

    override func tearDown() {
        StatusItemManager.setStatusItemVisible = statusItem
        super.tearDown()
    }

    private final class World {
        var isThere = true
        var answer: Result<OptionsPlusDocument, OptionsPlusProblem> = .failure(.notFound)
        /// Asked and not answered yet.
        var waiting: [(Result<OptionsPlusDocument, OptionsPlusProblem>) -> Void] = []
        var answersAtOnce = true
        var presented: [SettingsImportSheetViewController] = []
        var dismissed = 0
        var notices: [String] = []
    }

    private func makePane(_ own: OwnSettings, _ world: World) throws -> PreferencesGeneralViewController {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesGeneralViewController.self))
        let pane = try XCTUnwrap(storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.general) as? PreferencesGeneralViewController)
        pane.isAccessGranted = { true }
        pane.isPaused = { false }
        pane.isMenuBarIconHidden = { false }
        pane.updateStatus = { UpdateStatus() }
        pane.settingsFiles = own.center
        pane.hasOptionsPlusSettings = { world.isThere }
        pane.readOptionsPlus = { completion in
            if world.answersAtOnce { completion(world.answer) } else { world.waiting.append(completion) }
        }
        pane.presentSettingsSheet = { sheet, _ in
            _ = sheet.view
            world.presented.append(sheet)
        }
        pane.dismissSettingsSheet = { _ in world.dismissed += 1 }
        pane.showNotice = { text, _ in world.notices.append(text) }
        _ = pane.view
        return pane
    }

    private func click(_ button: NSButton?, file: StaticString = #filePath, line: UInt = #line) {
        guard let button, button.isEnabled else { return XCTFail("the button is off", file: file, line: line) }
        XCTAssertTrue(button.sendAction(button.action, to: button.target), file: file, line: line)
    }

    private func lines(_ list: NSTextView?) -> [String] {
        return list?.string.components(separatedBy: "\n") ?? []
    }

    func testTheRowIsThereOnlyWithSettingsOfOptionsPlus() throws {
        let world = World()
        world.isThere = false
        let pane = try makePane(OwnSettings(for: self), world)
        XCTAssertTrue(pane.optionsPlusRow.isHidden)
        XCTAssertEqual(pane.settingsFileSection.box.visibleRows.count, 1)
        let height = pane.view.fittingSize.height

        world.isThere = true
        pane.refreshSettingsFileState()
        XCTAssertFalse(pane.optionsPlusRow.isHidden)
        XCTAssertEqual(pane.settingsFileSection.box.visibleRows.count, 2)
        XCTAssertGreaterThan(pane.view.fittingSize.height, height)
        XCTAssertEqual(pane.optionsPlusRow.title, "Settings from Logi Options+")
        XCTAssertEqual(pane.optionsPlusRow.explanation, "Bring over your buttons, gestures, rings, thumb wheel, apps, pointer speed and SmartShift.")
        XCTAssertEqual(pane.importOptionsPlusButton.title, "Import…")
        XCTAssertEqual(pane.importOptionsPlusButton.accessibilityLabel(), "Import…, Settings from Logi Options+")
        XCTAssertEqual(pane.importSettingsButton.accessibilityLabel(), "Import…, Settings file")
        XCTAssertTrue(pane.importOptionsPlusButton.accessibilityTitleUIElement() as? NSTextField === pane.optionsPlusRow.titleLabel)
        pane.view.layoutSubtreeIfNeeded()
        XCTAssertFalse(pane.view.hasAmbiguousLayout)
        let button = pane.optionsPlusRow.convert(pane.importOptionsPlusButton.bounds, from: pane.importOptionsPlusButton)
        XCTAssertLessThanOrEqual(pane.optionsPlusRow.explanationLabel.frame.maxX, button.minX)

        world.isThere = false
        pane.refreshSettingsFileState()
        XCTAssertTrue(pane.optionsPlusRow.isHidden)
    }

    /// Without a test's own answer the pane reads nothing, and shows no row.
    func testThePaneAsTheAppMakesItReadsNothingUnderXCTest() throws {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesGeneralViewController.self))
        let pane = try XCTUnwrap(storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.general) as? PreferencesGeneralViewController)
        XCTAssertFalse(pane.hasOptionsPlusSettings())
        var answer: Result<OptionsPlusDocument, OptionsPlusProblem>?
        pane.readOptionsPlus { answer = $0 }
        guard case .failure(.notFound)? = answer else { return XCTFail("it answers at once that nothing is there") }
    }

    func testTheSheetAsksBeforeAnythingChanges() throws {
        let own = try OwnSettings(for: self)
        let world = World()
        world.answer = .success(try Fixture.document([Fixture.master3: [
            "c83": Fixture.key(80, [227]), "c86": Fixture.doNothing, "c195": Fixture.gestures(nil, Fixture.windowNavigation),
            "thumb_wheel_adapter": Fixture.thumbWheel("osx_volume_control", "X"), "mouse_settings": Fixture.pointer(0.4),
            "mouse_scroll_wheel_settings": Fixture.wheel(["sensitivity": 50, "mode": "RATCHET", "isScrollForceEnabled": true, "scrollForce": 40]),
        ]], apps: [.init(path: "/System/Applications/Music.app", slots: [Fixture.master3: ["c83": Fixture.media("NEXT_TRACK")]])]))
        let pane = try makePane(own, world)
        let before = try own.settings()
        click(pane.importOptionsPlusButton)

        let sheet = try XCTUnwrap(world.presented.last)
        XCTAssertEqual(sheet.titleLabel.stringValue, "Bring over these settings from Logi Options+?")
        XCTAssertEqual(sheet.detailLabel.stringValue, "For your MX Master 3. Nothing in Logi Options+ is changed.")
        XCTAssertNil(sheet.mousePopUp, "one mouse: nothing to choose")
        XCTAssertEqual(sheet.itemLabels.map(\.stringValue), [
            "Thumb wheel: Volume", "2 button and key actions", "Gestures", "Pointer speed: 1750 DPI", "Wheel mode: Ratchet",
            "Click firmness: 40%", "1 app on the list", "1 app with buttons of its own",
        ])
        XCTAssertEqual(lines(sheet.actionList), [
            "Back button: ⌘←", "Gesture button: Gesture Navigation", "Back button in Music: Next Track", "Gesture Down: ⌃↓ (named “App Exposé”)",
        ])
        XCTAssertEqual(lines(sheet.leftOutList), ["Forward button: “Do Nothing” has no counterpart in Scrollio"])
        XCTAssertEqual(sheet.leftOutList?.accessibilityLabel(), "Not brought over")
        XCTAssertEqual(sheet.noteLabel?.stringValue, "Buttons, gestures and values set in Logi Options+ replace the ones here. "
            + "Everything else stays as it is. Your current settings are saved first, so you can go back.")
        XCTAssertEqual(sheet.furtherNoteLabels.map(\.stringValue), [
            "Pointer speed and wheel settings reach the mouse only while “Let Scrollio manage this mouse” is on, under Mouse.",
        ])
        // It brings actions: Return is "Cancel", an import takes a click.
        XCTAssertEqual(sheet.closeButton.keyEquivalent, "\r")
        XCTAssertEqual(sheet.importButton?.keyEquivalent, "")
        XCTAssertFalse(sheet.view.hasAmbiguousLayout)

        click(sheet.closeButton)
        XCTAssertEqual(world.dismissed, 1)
        XCTAssertNil(pane.settingsSheet)
        XCTAssertEqual(try own.settings(), before)
        XCTAssertNil(own.center.latestBackup())
        XCTAssertTrue(world.notices.isEmpty)

        click(pane.importOptionsPlusButton)
        click(world.presented.last?.importButton)
        XCTAssertEqual(own.options.buttons.binding.count, 2)
        XCTAssertEqual(own.options.logiMouse.pointerDPI, 1750)
        XCTAssertFalse(own.options.logiMouseManaged)
        XCTAssertEqual(world.notices.count, 1)
        XCTAssertNil(pane.settingsSheet)
        XCTAssertNotNil(own.center.latestBackup())
        XCTAssertFalse(pane.previousSettingsRow.isHidden, "and there is a way back")
    }

    /// Against the settings that are here, not against Scrollio's defaults: every direction
    /// that changes, the mode, "Invert left and right", and an action that is replaced.
    func testTheSheetNamesEveryChangeToWhatIsHere() throws {
        let own = try OwnSettings(for: self)
        func here(_ id: Int, _ code: Int, _ action: String, _ more: String = "") -> String {
            return #"{"id":"00000000-0000-0000-0000-00000000000\#(id)","triggerEvent":{"type":"mouse","code":\#(code),"modifiers":0},"#
                + #""systemShortcutName":"\#(action)","isEnabled":true,"createdAt":1\#(more)}"#
        }
        try own.take(#""mouseGestureSettings":{"upAction":"copy","rightAction":"redo","mode":"interactive","invertHorizontal":true},"#
            + #""buttonBindings":["# + [here(1, 5, "mouseGestureNavigation"), here(2, 3, "find"), here(5, 1006, "paste"), here(3, 1005, "copy")].joined(separator: ",") + "],"
            + #""thumbWheelSettings":{"function":"zoom"},"logiMouseSettings":{"pointerDPI":800},"#
            + #""applications":[{"path":"/System/Applications/Music.app","buttons":{"binding":["# + here(4, 3, "undo") + "]}}]")
        // Left and Click are not listed: Scrollio's defaults, which are here and stay.
        let cards: JSON = [
            "up": Fixture.quickLaunch("MISSION_CONTROL"), "down": Fixture.media("MUTE"), "left": Fixture.system("SWITCH_BETWEEN_DESKTOPS_LEFT"),
            "right": Fixture.doNothing, "click": Fixture.quickLaunch("MISSION_CONTROL"),
        ]
        let preview = try own.center.previewOptionsPlus(Fixture.document([Fixture.master3: [
            "c82": Fixture.system("COPY"), "c83": Fixture.system("LOCK"), "c195": Fixture.gestures("custom_gesture", cards),
            "thumb_wheel_adapter": Fixture.thumbWheel("osx_volume_control", "X"), "mouse_settings": Fixture.pointer(0.4),
        ]], apps: [.init(path: "/System/Applications/Music.app", slots: [Fixture.master3: [
            "c83": Fixture.media("NEXT_TRACK"), "c195": Fixture.gestures("media_control", Fixture.mediaControl),
        ]])]), mouse: nil).get()
        let sheet = SettingsImportSheetViewController(content: .optionsPlus(preview))
        _ = sheet.view
        XCTAssertEqual(sheet.itemLabels.map(\.stringValue), [
            "Thumb wheel: Volume, instead of Zoom", "3 button and key actions", "Gestures", "Pointer speed: 1750 DPI, instead of 800 DPI",
            "1 app on the list", "1 app with buttons of its own", "1 app with gestures of its own",
        ])
        XCTAssertEqual(lines(sheet.actionList), [
            "Middle button: Copy", "Back button: Lock Screen, instead of Find and Paste", "Gesture button: Gesture Navigation",
            "Back button in Music: Next Track, instead of Undo",
            "Gesture Up: Mission Control, instead of Copy", "Gesture Down: Mute", "Gesture Right: No Action, instead of Redo",
            "Gestures: One action per hold, instead of Follow the hand", "Gestures: Invert left and right is turned off",
            "Gesture in Music, Up: Volume Up", "Gesture in Music, Down: Volume Down", "Gesture in Music, Left: Previous Track",
            "Gesture in Music, Right: Next Track", "Gesture in Music, Click: Play/Pause",
            "Gestures in Music: One action per hold, instead of Follow the hand", "Gestures in Music: Invert left and right is turned off",
        ])
        XCTAssertEqual(
            sheet.noteLabel?.stringValue,
            "Buttons, gestures and values set in Logi Options+ replace the ones here. Everything else stays as it is. "
                + "Your current settings are saved first, so you can go back."
        )
    }

    /// The same for the gestures of a button's own: a new set is listed whole, and a button
    /// that had its own and runs the shared ones now is not passed over.
    func testTheSheetNamesTheGesturesAButtonLosesAndGets() throws {
        let own = try OwnSettings(for: self)
        func here(_ id: Int, _ code: Int, _ gestures: String) -> String {
            return #"{"id":"00000000-0000-0000-0000-00000000000\#(id)","triggerEvent":{"type":"mouse","code":\#(code),"modifiers":0},"#
                + #""systemShortcutName":"mouseGestureNavigation","isEnabled":true,"createdAt":1\#(gestures)}"#
        }
        try own.take(#""buttonBindings":[\#(here(1, 1000, #","gestures":{"upAction":"paste","mode":"interactive"}"#)),\#(here(2, 2, ""))]"#)
        let preview = try own.center.previewOptionsPlus(Fixture.document([Fixture.master3: [
            "c82": Fixture.gestures("media_control", Fixture.mediaControl),
            "c195": Fixture.gestures(nil, Fixture.windowNavigation.merging(["down": Fixture.media("MUTE")]) { $1 }),
        ]]), mouse: nil).get()
        XCTAssertEqual(OptionsPlusChanges(preview).lines, [
            "Middle button: Gesture Navigation", "Gesture button: Gesture Navigation", "Gesture Down: Mute",
            "Gesture with Middle button, Up: Volume Up", "Gesture with Middle button, Down: Volume Down",
            "Gesture with Middle button, Left: Previous Track", "Gesture with Middle button, Right: Next Track",
            "Gesture with Middle button, Click: Play/Pause",
            "Gesture with Gesture button, Up: Mission Control, instead of Paste", "Gesture with Gesture button, Down: Mute",
            "Gestures with Gesture button: One action per hold, instead of Follow the hand",
        ])
        _ = try own.center.importSettings(preview.merged).get()
        XCTAssertEqual(own.options.buttons.binding.map { $0.gestures == nil }, [true, false])
    }

    /// A button set in Buttons or the menu bar while the sheet was open is not undone by it.
    func testAChangeMadeWhileTheSheetIsOpenStays() throws {
        let own = try OwnSettings(for: self)
        let world = World()
        world.answer = .success(try Fixture.document([Fixture.master3: ["c83": Fixture.system("COPY")]]))
        let pane = try makePane(own, world)
        click(pane.importOptionsPlusButton)
        let key = ButtonBinding(triggerEvent: RecordedEvent(type: .keyboard, code: 96, modifiers: 0, deviceFilter: nil), systemShortcutName: "paste")
        own.options.buttons.binding = [key]
        click(world.presented.last?.importButton)
        XCTAssertEqual(own.options.buttons.binding.map(\.systemShortcutName), ["paste", "copy"])
    }

    func testAnotherMouseIsChosenInTheSheet() throws {
        let own = try OwnSettings(for: self)
        own.center.optionsPlusRuns = { true }
        let world = World()
        world.answer = .success(try Fixture.document([
            Fixture.master3: ["c83": Fixture.system("COPY"), "mouse_settings": Fixture.pointer(0.4)], Fixture.master3S: ["c86": Fixture.system("PASTE")],
        ]))
        let pane = try makePane(own, world)
        click(pane.importOptionsPlusButton)
        let sheet = try XCTUnwrap(world.presented.last)
        let popUp = try XCTUnwrap(sheet.mousePopUp)
        XCTAssertEqual(popUp.itemTitles, ["MX Master 3", "MX Master 3S"])
        XCTAssertEqual(popUp.indexOfSelectedItem, 0)
        XCTAssertEqual((popUp.accessibilityTitleUIElement() as? NSTextField)?.stringValue, "Mouse")
        XCTAssertEqual(lines(sheet.actionList), ["Back button: Copy"])
        XCTAssertEqual(sheet.furtherNoteLabels.count, 2)
        XCTAssertEqual(sheet.furtherNoteLabels.last?.stringValue, "Logi Options+ keeps running after you quit it, and takes the same buttons. After the import, turn it off in System Settings › General › Login Items & Extensions, then restart your Mac.")

        popUp.selectItem(at: 1)
        XCTAssertTrue(popUp.sendAction(popUp.action, to: popUp.target))
        XCTAssertEqual(world.presented.count, 1, "the same sheet")
        XCTAssertEqual(sheet.mousePopUp?.indexOfSelectedItem, 1)
        XCTAssertEqual(sheet.detailLabel.stringValue, "For your MX Master 3S. Nothing in Logi Options+ is changed.")
        XCTAssertEqual(lines(sheet.actionList), ["Forward button: Paste"])
        XCTAssertEqual(sheet.furtherNoteLabels.count, 1, "no pointer speed for this one")
        XCTAssertEqual(sheet.preferredContentSize, sheet.view.frame.size)
        click(sheet.importButton)
        XCTAssertEqual(own.options.buttons.binding.map(\.systemShortcutName), ["paste"], "what the sheet showed last")
    }

    /// The window of a sheet that is up gets the height of what it shows next: with a taller
    /// one for the second mouse the title and the pop-up were above its edge.
    /// What was chosen among the rings stays with another mouse, and is what "Import" imports.
    func testTheChosenRingsAreImported() throws {
        let own = try OwnSettings(for: self)
        let world = World()
        var document = try Fixture.document([
            Fixture.master3: ["c83": Fixture.system("COPY")], Fixture.master3S: ["c83": Fixture.system("PASTE"), "c86": Fixture.system("COPY")],
        ])
        document.rings = OptionsPlusSample.rings()
        world.answer = .success(document)
        let pane = try makePane(own, world)
        click(pane.importOptionsPlusButton)
        let sheet = try XCTUnwrap(world.presented.last)
        XCTAssertEqual(sheet.ringRows.map(\.isChosen), [true, true])
        sheet.ringRows[0].checkBox.performClick(nil)
        let popUp = try XCTUnwrap(sheet.mousePopUp)
        popUp.selectItem(at: 1 - popUp.indexOfSelectedItem)
        sheet.mouseChosen(popUp)
        XCTAssertEqual(sheet.ringRows.map(\.isChosen), [false, true])
        click(sheet.importButton)
        XCTAssertEqual(own.options.ring, .default)
        XCTAssertEqual(own.options.application.applications.get(by: "/System/Applications/Music.app")?.usesGeneralRing, false)
    }

    func testTheSheetIsAsTallAsWhatItShows() throws {
        let own = try OwnSettings(for: self)
        let long = JSON(uniqueKeysWithValues: [82, 83, 86, 195, 196, 416].map { ("c\($0)", Fixture.system("COPY")) })
        let document = try Fixture.document([Fixture.master3: ["c83": Fixture.system("COPY")], Fixture.master3S: long])
        func preview(_ mouse: Int) throws -> SettingsImportSheetViewController.Content {
            return .optionsPlus(try own.center.previewOptionsPlus(document, mouse: mouse).get())
        }
        // A real sheet, on a window nobody sees: transparent, behind all others.
        let pane = NSViewController()
        pane.view = NSView(frame: NSRect(x: 0, y: 0, width: 700, height: 600))
        let window = NSWindow(contentViewController: pane)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        let sheet = SettingsImportSheetViewController(content: try preview(0))
        pane.presentAsSheet(sheet)
        sheet.view.window?.alphaValue = 0
        sheet.view.window?.ignoresMouseEvents = true
        addTeardownBlock {
            pane.dismiss(sheet)
            window.orderOut(nil)
        }
        let isUp = expectation(for: NSPredicate { _, _ in window.attachedSheet?.isVisible == true }, evaluatedWith: nil)
        wait(for: [isUp], timeout: 10)
        let small = sheet.preferredContentSize
        for mouse in [1, 0] {
            sheet.show(try preview(mouse))
            // (AppKit's own answer to a new size, if it has one, comes with the next turns.)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            XCTAssertEqual(sheet.preferredContentSize.height > small.height, mouse == 1)
            // (The window's own size: its content view is the sheet's view, whatever its height.)
            let shown = try XCTUnwrap(sheet.view.window)
            XCTAssertEqual(shown.contentRect(forFrameRect: shown.frame).size, sheet.preferredContentSize, "mouse \(mouse)")
        }
    }

    /// Only things without a counterpart: the sheet says which, and offers no import.
    func testASheetWithNothingToImport() throws {
        let world = World()
        world.answer = .success(try Fixture.document([Fixture.master3: ["c83": Fixture.doNothing]]))
        let pane = try makePane(OwnSettings(for: self), world)
        click(pane.importOptionsPlusButton)
        let sheet = try XCTUnwrap(world.presented.last)
        XCTAssertEqual(sheet.titleLabel.stringValue, "Nothing was brought over from Logi Options+")
        XCTAssertEqual(lines(sheet.leftOutList), ["Back button: “Do Nothing” has no counterpart in Scrollio"])
        XCTAssertEqual(sheet.importButton?.isEnabled, false)
        XCTAssertEqual(sheet.closeButton.keyEquivalent, "\r")
        XCTAssertNil(sheet.noteLabel)
    }

    /// What an action opens is written out whole, as for a file.
    func testWhatAnActionOpensIsShownInFull() throws {
        let world = World()
        let script = Fixture.card("open_file", "OPEN_FILE", ["type": "OPEN_FILE_FOLDER", "openFileFolder": ["path": "/Users/someone/sync\u{202E}.sh"]])
        world.answer = .success(try Fixture.document([Fixture.master3: ["c83": script]]))
        let pane = try makePane(OwnSettings(for: self), world)
        click(pane.importOptionsPlusButton)
        let sheet = try XCTUnwrap(world.presented.last)
        XCTAssertEqual(lines(sheet.launchList), [#"Back button: opens the file /Users/someone/sync\u{202E}.sh"#])
        XCTAssertEqual(sheet.launchHintLabel?.stringValue, "Each starts at a press of its button. Import them only if you know what they do.")
    }

    func testEachProblemIsSaidInPlainWords() throws {
        let world = World()
        let pane = try makePane(OwnSettings(for: self), world)
        let expected: [(OptionsPlusProblem, String)] = [
            (.notFound, "Scrollio could not read the settings of Logi Options+."),
            (.cannotRead("Operation not permitted"), "Scrollio could not read the settings of Logi Options+. Operation not permitted"),
            (.notUnderstood, "Scrollio does not understand the settings this version of Logi Options+ keeps."),
            (.nothingToBring, "Logi Options+ keeps no settings of your own for a mouse on this Mac."),
        ]
        for (problem, text) in expected {
            world.answer = .failure(problem)
            click(pane.importOptionsPlusButton)
            let sheet = try XCTUnwrap(world.presented.last)
            XCTAssertEqual(sheet.titleLabel.stringValue, "Nothing was brought over from Logi Options+")
            XCTAssertEqual(sheet.detailLabel.stringValue, text)
            XCTAssertNil(sheet.importButton)
            click(sheet.closeButton)
        }
        XCTAssertEqual(world.presented.count, expected.count)
    }

    /// The button is off while the settings are read, so a double click reads them once; a
    /// pane that is gone by then shows nothing.
    func testASecondClickWhileItReadsDoesNothing() throws {
        let world = World()
        world.answersAtOnce = false
        weak var gone: PreferencesGeneralViewController?
        try autoreleasepool {
            let pane = try makePane(OwnSettings(for: self), world)
            gone = pane
            click(pane.importOptionsPlusButton)
            XCTAssertFalse(pane.importOptionsPlusButton.isEnabled)
            pane.importOptionsPlusClicked(pane.importOptionsPlusButton)
            XCTAssertEqual(world.waiting.count, 1)
            world.waiting.removeFirst()(.failure(.nothingToBring))
            XCTAssertTrue(pane.importOptionsPlusButton.isEnabled)
            XCTAssertEqual(world.presented.count, 1)
            click(pane.importOptionsPlusButton)
        }
        XCTAssertNil(gone, "the question does not hold the pane")
        world.waiting.removeFirst()(.failure(.nothingToBring))
        XCTAssertEqual(world.presented.count, 1)
    }
}

// MARK: - The rings

/// Files in the form of the service that keeps the rings.
private enum RingFixture {

    /// What a place holds.
    indirect enum Place {
        /// An action without a definition.
        case plain(String)
        case defined(String, JSON, name: String)
        case macro(String, [Step])
        case folder(String, [Place])
    }

    enum Step {
        case plain(String)
        case defined(String, JSON)
    }

    static func keyboardKey(_ code: Int, _ flags: UInt64, _ written: String, types: String = "x") -> String {
        return "ControlOrCommand+Key___4108___\(written)___mac-\(code)#¤%&+?\(flags)#¤%&+?\(types)#¤%&+?com.apple.keylayout.US"
    }

    /// `flags` with the bits of the left keys, as they are stored.
    static func keys(_ code: Int, _ flags: CGEventFlags, _ written: String, name: String) -> Place {
        return .defined("$@Generic___@KeyboardKey", ["keyboardKey": keyboardKey(code, flags.rawValue | 0x9, written)], name: name)
    }

    /// As the ring's window makes them: a macro with one step.
    static func open(_ target: String, name: String) -> Place {
        return .macro(name, [.plain("$@Generic___@ExecuteApplication___" + target)])
    }

    static func file(_ path: String, name: String) -> Place {
        return .defined("$@Generic___@ShellExecute", ["filePath": path], name: name)
    }

    static func profile(_ places: [Int: Place]) -> JSON {
        var actions: [JSON] = []
        var macros: [JSON] = []
        var folders: [JSON] = []
        var count = 0
        func reference(_ place: Place) -> String {
            count += 1
            let id = String(format: "%032X", count)
            switch place {
            case .plain(let reference):
                return reference
            case .defined(let template, let parameters, let name):
                let own = "$@Generic___@ProfileAction___" + id
                actions.append([
                    "name": own, "displayName": name, "templateActionName": template, "actionParameters": ["parameters": parameters, "count": 1] as JSON,
                ])
                return own
            case .macro(let name, let steps):
                var commands: [JSON] = []
                let all = steps.enumerated().map { index, step -> String in
                    guard case .defined(let template, let parameters) = step else {
                        guard case .plain(let own) = step else { return "" }
                        return own
                    }
                    commands.append(["name": "\(id)-\(index)", "templateName": template, "actionParameters": parameters])
                    return "\(id)-\(index)"
                }
                macros.append(["name": id, "displayName": name, "actions": all, "actionEditorCommands": commands])
                return "$@Generic___@Macro___" + id
            case .folder(let name, let content):
                folders.append(["name": id, "displayName": "Folder", "controls": content.enumerated().map { controls($0.offset, reference($0.element)) }])
                let own = "$@Generic___@ProfileAction___" + id
                actions.append([
                    "name": own, "displayName": name, "templateActionName": "$@Generic___@OpenFolder",
                    "actionParameters": ["parameters": ["folderName": id]] as JSON,
                ])
                return own
            }
        }
        func controls(_ place: Int, _ reference: String?) -> JSON {
            return ["controlId": place, "pressAction": reference ?? NSNull(), "rotateAction": NSNull()]
        }
        // (Not in order: only the number of a place says where it is.)
        let ring = (0..<8).reversed().map { controls($0, places[$0].map(reference)) }
        return [
            "$type": "Something.Of.Theirs", "deviceType": "Loupedeck72",
            "layout": ["layoutModes": [["workspaces": [["pressPages": [["controls": ring]]]]]], "folderPages": folders] as JSON,
            "profileActions": actions, "macroCommands": macros,
        ]
    }

    /// The ring of a new installation, with `changes`.
    static func asInstalled(_ changes: [Int: Place?] = [:]) -> [Int: Place] {
        func key(_ written: String) -> Step { return .defined("$@Generic___@KeyboardKey", ["keyboardKey": "A___4108___\(written)___"]) }
        func text(_ length: Int) -> Step { return .defined("$@Generic___@SendText", ["text": String(repeating: "a", count: length)]) }
        var places: [Int: Place] = [
            0: .plain("$DefaultMac___MediaPlayPause"),
            1: .macro("New Note", [key("Cmd+Space"), text(5), key("Return"), key("Cmd+N")]),
            2: .folder("Explore AI", [
                .macro("Reply with ChatGPT", [
                    key("Cmd+C"), .plain("$@Generic___@ExecuteApplication___https://chatgpt.com"), .plain("$@Generic___@Sleep___1000"), text(149),
                    key("Cmd+V"), key("Return"),
                ]),
                open("https://www.perplexity.ai/", name: "Ask Perplexity"), open("https://gemini.google.com/", name: "Rephrase with Gemini"),
                open("https://copilot.microsoft.com/", name: "Open MS Copilot"),
            ]),
            3: keys(12, [.maskCommand, .maskControl], "Cmd+Ctrl+Q", name: "Lock Workstation"),
            4: open("/Applications/logioptionsplus.app||", name: "Logi Options+"),
            5: keys(23, [.maskCommand, .maskShift], "Cmd+Shift+5", name: "Screenshot"),
            6: keys(49, [.maskCommand, .maskControl], "Cmd+Ctrl+Space", name: "Emoji"),
            7: .plain("$DefaultMac___Finder"),
        ]
        for (place, change) in changes { places[place] = change }
        return places
    }

    static func stored(_ application: String, _ places: [Int: Place], process: String? = nil, shown: String? = nil) -> OptionsPlusRings.Stored {
        var info: JSON = ["name": application, "processOrBundleName": NSNull()]
        if let process { info["processOrBundleName"] = process }
        if let shown { info["displayName"] = shown }
        return .init(application: application, info: Fixture.data(info), profile: Fixture.data(profile(places)))
    }

    static let everyApp = OptionsPlusRings.everyApp

    /// `apps`: what is on the Mac, by identifier.
    static func rings(_ stored: [OptionsPlusRings.Stored], apps: [String: String] = [:]) -> OptionsPlusRings {
        return OptionsPlusRings(stored) { names in
            names.names.compactMap { name in apps[name].map { .app(.init(path: $0, bundleID: name)) } }.first ?? .unclear
        }
    }

    static var world: OptionsPlusTranslation.World {
        var world = OptionsPlusTranslation.World.live
        world.appExists = { _ in true }
        world.targetExists = { _ in true }
        return world
    }
}

final class OptionsPlusRingStoreTests: XCTestCase {

    private var folder: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        folder = try temporaryFolder(for: self).appendingPathComponent("Loupedeck72", isDirectory: true)
    }

    private func write(_ application: String, _ profiles: [String: Data], info: JSON? = [:]) throws {
        let own = folder.appendingPathComponent(application, isDirectory: true)
        try FileManager.default.createDirectory(at: own.appendingPathComponent("Profiles"), withIntermediateDirectories: true)
        if let info { try Fixture.data(info).write(to: own.appendingPathComponent("ApplicationInfo.json")) }
        for (id, data) in profiles {
            let profile = own.appendingPathComponent("Profiles/\(id)", isDirectory: true)
            try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
            try data.write(to: profile.appendingPathComponent("ProfileInfo.json"))
        }
    }

    private func path(_ application: String, _ profile: String = "A") -> URL {
        return folder.appendingPathComponent("\(application)/Profiles/\(profile)/ProfileInfo.json")
    }

    private var store: LogiOptionsPlusRingStore {
        return LogiOptionsPlusRingStore(folder: folder, beforeNextTry: {})
    }

    private let ring = Fixture.data(RingFixture.profile([0: .plain("$DefaultMac___Finder")]))
    private let other = Fixture.data(RingFixture.profile([:]))

    func testEveryAppsProfileInUseIsRead() throws {
        XCTAssertFalse(store.isThere)
        XCTAssertTrue(store.rings().isEmpty, "a Mac without Options+")
        try write(RingFixture.everyApp, ["A": other, "B": ring], info: ["defaultProfileName": "B"])
        try write("com.example.Notes", ["C": ring], info: ["defaultProfileName": NSNull()])
        XCTAssertTrue(store.isThere)
        let rings = store.rings()
        XCTAssertEqual(rings.map(\.application), [RingFixture.everyApp, "com.example.Notes"])
        XCTAssertEqual(rings.map(\.profile), [ring, ring])
        XCTAssertNotNil(rings[0].info)
    }

    func testAnAppWithSeveralProfilesAndNoneInUseIsNotGuessed() throws {
        try write("a", ["A": other, "B": ring])
        try write("b", ["A": ring], info: ["defaultProfileName": "../../a/Profiles/B"])
        try write("c", ["A": ring], info: nil)
        try write("d", [:])
        let rings = store.rings()
        XCTAssertEqual(rings.map(\.application), ["a", "b", "c"], "an app without a profile has no ring")
        XCTAssertEqual(rings.map { $0.profile != nil }, [false, true, true], "the only profile is the one in use")
    }

    /// What is no file of the service's own: a link, a folder, one that is too large, no JSON,
    /// one that is nested too deeply.
    func testDamagedFilesAreHandedOnAsUnreadable() throws {
        let deep = Data((String(repeating: #"{"a":"#, count: 200) + "1" + String(repeating: "}", count: 200)).utf8)
        for (name, data) in [("cut", ring.dropLast(40)), ("deep", deep), ("empty", Data()), ("list", Data("[1]".utf8))] {
            try write(name, ["A": Data(data)])
        }
        try write("folder", [:])
        try FileManager.default.createDirectory(at: path("folder"), withIntermediateDirectories: true)
        try write("large", ["A": Data(repeating: UInt8(ascii: " "), count: LogiOptionsPlusRingStore.maximumFileSize + 1)])
        try write("linked", ["A": ring])
        try FileManager.default.moveItem(at: path("linked"), to: folder.appendingPathComponent("elsewhere.json"))
        try FileManager.default.createSymbolicLink(at: path("linked"), withDestinationURL: folder.appendingPathComponent("elsewhere.json"))
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link"), withDestinationURL: folder.appendingPathComponent("cut"))
        let rings = store.rings()
        XCTAssertEqual(rings.map(\.application), ["cut", "deep", "empty", "folder", "large", "linked", "list"], "no app that is only a link")
        XCTAssertTrue(rings.allSatisfy { $0.profile == nil })
        // Each is named, and none ends the import.
        let offered = RingFixture.rings(rings, apps: ["cut": "/Applications/Cut.app"]).offers(world: RingFixture.world)
        XCTAssertTrue(offered.offers.isEmpty)
        XCTAssertEqual(offered.leftOut.first, "Cut › Shortcut Ring: could not be read")
        XCTAssertEqual(offered.leftOut.count, 7)
    }

    /// An app whose folder cannot be looked into was passed over without a word.
    func testAFolderThatCannotBeReadIsNamed() throws {
        try write("a", ["A": ring])
        try write("b", ["A": ring])
        try write("c", ["A": ring])
        let locked = [folder.appendingPathComponent("a"), folder.appendingPathComponent("b/Profiles")]
        func set(_ mode: Int, _ urls: [URL]) throws {
            for url in urls { try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path) }
        }
        addTeardownBlock { try? set(0o700, [self.folder] + locked) }
        try set(0, locked)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("d"), withIntermediateDirectories: true)
        let rings = store.rings()
        XCTAssertEqual(rings.map(\.application), ["a", "b", "c"], "an app without a folder for profiles has no ring")
        XCTAssertEqual(rings.map { $0.profile != nil }, [false, false, true])
        try set(0, [folder])
        XCTAssertEqual(store.rings().map(\.application), [RingFixture.everyApp])
        XCTAssertEqual(RingFixture.rings(store.rings()).offers(world: RingFixture.world).leftOut, ["Shortcut Ring: could not be read"])
    }

    func testAFileThatIsJustBeingWrittenIsReadAgain() throws {
        try write("a", ["A": Data(ring.dropLast(40))])
        var store = self.store
        var tries = 0
        store.beforeNextTry = { [ring, path = path("a")] in
            tries += 1
            if tries == 2 { try? ring.write(to: path) }
        }
        XCTAssertEqual(store.rings().map(\.profile), [ring])
        XCTAssertEqual(tries, 2)
    }

    func testOnlyReadAndNeverUnderXCTest() throws {
        try write("a", ["A": Data([0xEF, 0xBB, 0xBF]) + ring])
        let before = try FileManager.default.attributesOfItem(atPath: path("a").path)
        XCTAssertEqual(store.rings().map(\.profile), [ring], "without the mark in front")
        let after = try FileManager.default.attributesOfItem(atPath: path("a").path)
        XCTAssertEqual(before[.modificationDate] as? Date, after[.modificationDate] as? Date)
        XCTAssertEqual(try FileManager.default.subpathsOfDirectory(atPath: folder.path).count, 5, "nothing new")
        XCTAssertNil(LogiOptionsPlusRingStore.live.folder)
        XCTAssertFalse(LogiCenter.hasOptionsPlusSettings)
    }
}

final class OptionsPlusRingsTests: XCTestCase {

    private typealias Offer = OptionsPlusRingOffer

    private func offers(_ places: [Int: RingFixture.Place]) -> (offers: [OptionsPlusRingOffer], leftOut: [String]) {
        return RingFixture.rings([RingFixture.stored(RingFixture.everyApp, places)]).offers(world: RingFixture.world)
    }

    /// The place on top of a ring for every app that holds only this.
    private func place(_ place: RingFixture.Place) -> ShortcutRingPlace? {
        return offers([0: place]).offers.first?.places[0]
    }

    private func leftOut(_ place: RingFixture.Place) -> [String] {
        return offers([0: place]).leftOut
    }

    func testThePlacesGoClockwiseFromTheTop() throws {
        let ring = offers([0: .plain("$DefaultMac___VolumeUp"), 2: .plain("$DefaultMac___MediaNextTrack"), 7: .plain("$DefaultMac___VolumeMute")])
        let offer = try XCTUnwrap(ring.offers.first)
        XCTAssertEqual(offer.places.map(\.action), ["volumeUp", "", "mediaNextTrack", "", "", "", "", "volumeMute"])
        XCTAssertEqual(offer.count, 3)
        XCTAssertEqual(offer.name, "Shortcut Ring")
        XCTAssertTrue(ring.leftOut.isEmpty, "an empty place is nothing to say")
    }

    func testKeyCombinations() {
        XCTAssertEqual(place(RingFixture.keys(14, .maskCommand, "Cmd+E", name: "Merge Layers")),
                       ShortcutRingPlace(action: "custom::14:1048576", label: ShortcutLabel(name: "Merge Layers", icon: nil)), "without the bits of the left keys")
        for name in ["Cmd+Opt+E", "⌥⌘E", "Command Option E"] {
            XCTAssertEqual(place(RingFixture.keys(14, [.maskCommand, .maskAlternate], "Cmd+Opt+E", name: name)),
                           ShortcutRingPlace(action: "custom::14:1572864"), "“\(name)” only says the keys")
        }
        XCTAssertEqual(place(RingFixture.keys(123, .maskAlternate, "Opt+Left", name: "Word"))?.action, "custom::123:8912896", "an arrow with Fn, as it is recorded")
        // In a macro of one step they are the same keys.
        let inAMacro = RingFixture.Place.macro("Merge", [.defined("$@Generic___@KeyboardKey", ["keyboardKey": RingFixture.keyboardKey(14, 1_048_584, "Cmd+E")])])
        XCTAssertEqual(place(inAMacro), ShortcutRingPlace(action: "custom::14:1048576", label: ShortcutLabel(name: "Merge", icon: nil)))
        // A mark that joins with the separator before it to one character.
        let joining = RingFixture.keyboardKey(14, 1_048_584, "Cmd+E", types: "\u{301}")
        XCTAssertEqual(place(.defined("$@Generic___@KeyboardKey", ["keyboardKey": joining], name: "Accent"))?.action, "custom::14:1048576")
    }

    func testKeysOfAListedActionBecomeItWhereItSaysTheSame() {
        XCTAssertEqual(place(RingFixture.keys(8, .maskCommand, "Cmd+C", name: "Cmd+C")), ShortcutRingPlace(SystemShortcut.copy))
        XCTAssertEqual(place(RingFixture.keys(8, .maskCommand, "Cmd+C", name: "copy")), ShortcutRingPlace(SystemShortcut.copy))
        XCTAssertEqual(place(RingFixture.keys(12, [.maskCommand, .maskControl], "Cmd+Ctrl+Q", name: "Lock Screen")), ShortcutRingPlace(SystemShortcut.lockScreen))
        // ⌘D is Duplicate on the list and Deselect in Photoshop: the name stays.
        XCTAssertEqual(place(RingFixture.keys(2, .maskCommand, "Cmd+D", name: "Deselect")),
                       ShortcutRingPlace(action: "custom::2:1048576", label: ShortcutLabel(name: "Deselect", icon: nil)))
    }

    /// A place never becomes another action than it was. ⌘Space called "Raycast" opened
    /// Spotlight, and ⌃← called "Word Left" went to another desktop.
    func testKeysUnderAnotherNameStayTheKeys() {
        let named: [(code: Int, flags: CGEventFlags, name: String, action: String)] = [
            (49, .maskCommand, "Raycast", "custom::49:1048576"), (21, [.maskCommand, .maskShift], "CleanShot Area", "custom::21:1179648"),
            (123, [.maskControl, .maskSecondaryFn], "Word Left", "custom::123:8650752"), (103, .maskSecondaryFn, "Full Screen", "custom::103:8388608"),
            (12, [.maskCommand, .maskControl], "Lock Workstation", "custom::12:1310720"),
        ]
        for (code, flags, name, action) in named {
            XCTAssertEqual(place(RingFixture.keys(code, flags, "?", name: name)), ShortcutRingPlace(action: action, label: ShortcutLabel(name: name, icon: nil)), name)
        }
        // The Dock shows the desktop, and the desktops are switched, without these keys.
        XCTAssertEqual(place(RingFixture.keys(103, .maskSecondaryFn, "F11", name: "F11")), ShortcutRingPlace(action: "custom::103:8388608"))
        XCTAssertEqual(place(RingFixture.keys(103, .maskSecondaryFn, "F11", name: "Show Desktop"))?.action, "custom::103:8388608")
        XCTAssertEqual(place(RingFixture.keys(123, [.maskControl, .maskSecondaryFn], "Ctrl+Left", name: "Ctrl+Left"))?.action, "custom::123:8650752")
    }

    /// A listed action sends the keys System Settings has for it: only while those are the
    /// ring's own does a place become it.
    func testAListedActionIsTakenOnlyWhileItSendsTheseKeys() {
        defer { SystemShortcut.setTestingSystemShortcutState(nil) }
        let area = RingFixture.keys(21, [.maskCommand, .maskShift], "Cmd+Shift+4", name: "Cmd+Shift+4")
        XCTAssertEqual(place(area), ShortcutRingPlace(action: "custom::21:1179648"), "macOS does not say that it is on")
        var state = SystemShortcut.SystemShortcutState()
        state.resolved["screenshotSelection"] = (21, 1_179_648)
        state.characters["screenshotSelection"] = "4"
        SystemShortcut.setTestingSystemShortcutState(state)
        XCTAssertEqual(place(area), ShortcutRingPlace(SystemShortcut.screenshotSelection), "set there to the same keys")
        state.resolved["screenshotSelection"] = (19, 1_179_648)
        state.characters["screenshotSelection"] = "2"
        SystemShortcut.setTestingSystemShortcutState(state)
        XCTAssertEqual(place(area), ShortcutRingPlace(action: "custom::21:1179648"))
        let named = RingFixture.keys(21, [.maskCommand, .maskShift], "Cmd+Shift+4", name: SystemShortcut.screenshotSelection.localizedName)
        XCTAssertEqual(place(named)?.action, "custom::21:1179648")
        // The buttons are not asked about this: recorded keys stay recorded keys there.
        XCTAssertEqual(OptionsPlusCard.action(of: Fixture.key(33, [225, 227]), on: 416), .action("custom::21:1179648", nil))
    }

    /// Keys without a name are called by a listed action only when that is what they do in every
    /// app: ⌘N in Mail is no "New Finder Window".
    func testKeysWithoutANameAreNotGivenOneThatIsWrongInAnApp() {
        let staying: [(code: Int, flags: CGEventFlags)] = [
            (45, .maskCommand), (51, .maskCommand), (2, .maskCommand), (18, .maskCommand), (32, .maskCommand), (45, [.maskCommand, .maskShift]),
            (13, .maskCommand), (46, .maskCommand), (4, .maskCommand), (48, .maskControl), (3, [.maskCommand, .maskControl]), (49, .maskCommand),
        ]
        for (code, flags) in staying {
            let place = place(RingFixture.keys(code, flags, "keys", name: "keys"))
            XCTAssertEqual(place, ShortcutRingPlace(action: "custom::\(code):\(flags.rawValue)"))
            // And it is shown as its keys, where the lists of the sheet name an action.
            let offer = OptionsPlusRingOffer(application: nil, places: [place ?? .empty], here: .nothingSet, isChosen: true)
            let keys = ButtonTriggerNaming.shortcutText(type: .keyboard, code: UInt16(code), modifiers: flags.rawValue)
            XCTAssertEqual(OptionsPlusRingText.places(of: offer), ["Top: " + keys])
        }
        for (code, flags, listed) in [
            (6, .maskCommand, SystemShortcut.undo), (6, [.maskCommand, .maskShift], SystemShortcut.redo), (7, .maskCommand, SystemShortcut.cut),
            (9, .maskCommand, SystemShortcut.paste), (0, .maskCommand, SystemShortcut.selectAll), (3, .maskCommand, SystemShortcut.find),
            (12, [.maskCommand, .maskControl], SystemShortcut.lockScreen),
        ] as [(Int, CGEventFlags, SystemShortcut.Shortcut)] {
            XCTAssertEqual(place(RingFixture.keys(code, flags, "keys", name: "keys")), ShortcutRingPlace(listed), listed.identifier)
        }
        // Under its own name it is what somebody called it.
        XCTAssertEqual(place(RingFixture.keys(2, .maskCommand, "Cmd+D", name: SystemShortcut.duplicateFile.localizedName)), ShortcutRingPlace(SystemShortcut.duplicateFile))
    }

    func testAnEmptyNameIsNoName() {
        XCTAssertEqual(place(RingFixture.keys(14, .maskCommand, "Cmd+E", name: "")), ShortcutRingPlace(action: "custom::14:1048576"))
        let ring = offers([
            0: .folder("", []), 1: .macro(" ", [.plain("a"), .plain("b")]), 2: .defined("$Photoshop___Fill", [:], name: ""),
            3: .defined("$@Generic___@KeyboardKey", ["keyboardKey": "Insert___1___Insert___"], name: ""), 4: .defined("$@Generic___@EasySwitch", [:], name: ""),
            5: .defined("$@Generic___@SomethingNew", [:], name: ""), 6: RingFixture.open("/Applications/Notes.app|--all|", name: ""),
        ])
        XCTAssertEqual(ring.leftOut, [
            "Shortcut Ring, Top: a folder, which a ring in Scrollio cannot hold", "Shortcut Ring, Top right: an action with several steps",
            "Shortcut Ring, Right: an action of a Logitech plugin", "Shortcut Ring, Bottom right: “Insert” has no counterpart in Scrollio",
            "Shortcut Ring, Bottom: “Easy-Switch” has no counterpart in Scrollio", "Shortcut Ring, Bottom left: an action Scrollio does not know",
            "Shortcut Ring, Left: “Notes” has no counterpart in Scrollio",
        ])
    }

    /// Nothing of an identifier is printed as if it were a name.
    func testAnUnknownActionIsNotNamedByAPieceOfItsIdentifier() {
        for reference in ["$@Generic___@Something___https://example.com/reports", "$@Generic___@Macro___0A1B", "whatever.it/is", "$DefaultMac___NewInALaterVersion"] {
            XCTAssertEqual(leftOut(.plain(reference)), ["Shortcut Ring, Top: an action Scrollio does not know"], reference)
        }
        XCTAssertEqual(leftOut(.plain("$@Generic___@ExecuteApplication___https://example.com/reports|x|")), ["Shortcut Ring, Top: “example.com/reports” has no counterpart in Scrollio"])
    }

    /// What a place opens has no name of its own here: said once, and only when one said more
    /// than what is opened.
    func testNamesOfWhatIsOpenedDoNotComeOver() {
        let line = "Shortcut Ring: your names for apps, files and web addresses, because Scrollio shows their own names"
        XCTAssertEqual(offers([
            0: RingFixture.open("/Applications/Notes.app||", name: "Diary"), 1: RingFixture.open("https://example.com/a", name: "Timesheet"),
        ]).leftOut, [line])
        for (target, name) in [
            ("/Applications/Notes.app||", "notes"), ("/System/Applications/VoiceMemos.app||", "Voice Memos"), ("https://www.google.com", "Google"),
            ("https://example.com/a", "example.com/a"), ("https://example.com/a", ""),
        ] {
            XCTAssertEqual(leftOut(RingFixture.open(target, name: name)), [], name)
        }
        XCTAssertEqual(leftOut(RingFixture.file("/Users/someone/Plan.pdf", name: "open")), [])
        XCTAssertEqual(leftOut(RingFixture.file("/Users/someone/Plan.pdf", name: "Plan")), [])
    }

    func testWhatIsNotOnThisMacDoesNotComeOver() {
        var world = RingFixture.world
        world.targetExists = { !$0.path.contains("Gone") }
        let ring = RingFixture.rings([RingFixture.stored(RingFixture.everyApp, [
            0: RingFixture.open("/Applications/Gone.app||", name: "Old Editor"), 1: RingFixture.file("/Users/other/Gone.pdf", name: ""),
            2: RingFixture.open("https://example.com", name: "Example"),
        ])]).offers(world: world)
        XCTAssertEqual(ring.offers.first?.places.map(\.isEmpty), [true, true, false, true, true, true, true, true])
        XCTAssertEqual(ring.leftOut, ["Shortcut Ring, Top: “Old Editor”, which is not on this Mac", "Shortcut Ring, Top right: “Gone.pdf”, which is not on this Mac"])
    }

    /// None was ever seen with more; should there be more, it is said once.
    func testWhatGoesBeyondEightPlacesIsNamedOnce() throws {
        func page(_ places: [Int]) -> JSON {
            return ["controls": places.map { ["controlId": $0, "pressAction": "$DefaultMac___VolumeUp"] as JSON }]
        }
        func leftOut(_ modes: [JSON]) -> (offers: [OptionsPlusRingOffer], leftOut: [String]) {
            let profile: JSON = ["layout": ["layoutModes": modes] as JSON]
            return RingFixture.rings([.init(application: RingFixture.everyApp, info: nil, profile: Fixture.data(profile))]).offers(world: RingFixture.world)
        }
        let line = "Shortcut Ring: what goes beyond the eight places of a ring in Scrollio"
        XCTAssertEqual(leftOut([["workspaces": [["pressPages": [page([0]), page([])]]]]]).leftOut, [])
        for modes in [
            [["workspaces": [["pressPages": [page([0, 8, 9])]]]]], [["workspaces": [["pressPages": [page([0]), page([1]), page([2])]]]]],
            [["workspaces": [["pressPages": [page([0])]], ["pressPages": [page([1])]]]]], [["workspaces": [["pressPages": [page([0])]]]], ["workspaces": [["pressPages": [page([1])]]]]],
        ] as [[JSON]] {
            XCTAssertEqual(leftOut(modes).leftOut, [line])
            XCTAssertEqual(leftOut(modes).offers.first?.count, 1)
        }
        XCTAssertEqual(leftOut([["workspaces": [["pressPages": [page([]), page([1])]]]]]).leftOut, [line], "also when the first page is empty")
    }

    func testKeysNobodyKnowsStayBehind() {
        let texts = [
            "Insert___269222921___Insert___", "", "KeyA___1033___A___win-65#¤%&+?0#¤%&+?1033#¤%&+?30", "KeyA___1___A___mac-200#¤%&+?0",
            "KeyA___1___A___mac-0", "KeyA___1___A___mac-0#¤%&+?x", "Cmd___1___Cmd___mac-55#¤%&+?1048576#¤%&+?",
        ]
        for text in texts {
            XCTAssertEqual(leftOut(.defined("$@Generic___@KeyboardKey", ["keyboardKey": text], name: "Mine")), ["Shortcut Ring, Top: “Mine” has no counterpart in Scrollio"], text)
        }
    }

    func testWhatIsOpened() {
        func app(_ path: String, _ kind: OpenTargetKind, _ bundleID: String? = nil) -> ShortcutRingPlace {
            return ShortcutRingPlace(openTarget: .init(path: path, bundleID: bundleID, arguments: "", kind: kind))
        }
        XCTAssertEqual(place(RingFixture.open("/Applications/Notes.app||", name: "Notes")), app("/Applications/Notes.app", .application))
        XCTAssertEqual(place(RingFixture.open("https://example.com/a?b=c", name: "Web")), app("https://example.com/a?b=c", .url))
        XCTAssertEqual(place(RingFixture.file("/Users/someone/Plan.pdf", name: "open")), app("/Users/someone/Plan.pdf", .file))
        XCTAssertEqual(place(RingFixture.file("/Users/someone/sync.sh", name: "open")), app("/Users/someone/sync.sh", .file), "opened with its app, never run")
        for odd in ["/Applications/Notes.app|--all|", "notepad.exe", "file:///etc/passwd", "~/x"] {
            XCTAssertEqual(leftOut(RingFixture.open(odd, name: "Odd")), ["Shortcut Ring, Top: “Odd” has no counterpart in Scrollio"], odd)
        }
    }

    func testTheActionsOfMacOSBothHave() {
        let listed = [
            "MediaPlayPause": "mediaPlayPause", "MediaNextTrack": "mediaNextTrack", "MediaPrevTrack": "mediaPreviousTrack", "VolumeUp": "volumeUp",
            "VolumeDown": "volumeDown", "VolumeMute": "volumeMute", "BrightnessUp": "brightnessUp", "BrightnessDown": "brightnessDown", "PreviousApp": "switchApp",
        ]
        for (theirs, ours) in listed { XCTAssertEqual(place(.plain("$DefaultMac___" + theirs))?.action, ours, theirs) }
        for name in ["Finder", "SystemPreferences", "ActivityMonitor"] {
            guard let app = place(.plain("$DefaultMac___" + name))?.openTarget else { XCTFail(name); continue }
            XCTAssertTrue(FileManager.default.fileExists(atPath: app.path), app.path)
            XCTAssertEqual(Bundle(path: app.path)?.bundleIdentifier, app.bundleID)
        }
        XCTAssertEqual(leftOut(.plain("$DefaultMac___ResetVolume")), ["Shortcut Ring, Top: “Reset Volume” has no counterpart in Scrollio"])
        XCTAssertEqual(leftOut(.defined("$DefaultMac___Loupedeck.DefaultMacPlugin.ExecuteAppleScript", ["file": "/a.scpt"], name: "My script")),
                       ["Shortcut Ring, Top: “My script”, an action of a Logitech plugin"])
    }

    func testWhatHasNoCounterpartIsNamedWithItsPlace() {
        let ring = offers([
            0: .folder("Explore AI", [.plain("$DefaultMac___Finder")]),
            1: .macro("Reply", [.plain("$@Generic___@Sleep___5"), .plain("$@Generic___@Sleep___6")]),
            2: .defined("$@Generic___@EasySwitch", ["device": ""], name: "Easy Switch"),
            3: .plain("$ChromeExtension___Loupedeck.ChromeExtensionPlugin.Actions.NewTab"),
            4: .defined("$Photoshop___Fill", [:], name: "Generative Fill"),
            5: .plain("$@Generic___@ProfileAction___gone"), 6: .plain("$DefaultMac___VolumeUp"),
        ])
        XCTAssertEqual(ring.leftOut, [
            "Shortcut Ring, Top: the folder “Explore AI”, which a ring in Scrollio cannot hold",
            "Shortcut Ring, Top right: “Reply”, which has several steps", "Shortcut Ring, Right: “Easy Switch” has no counterpart in Scrollio",
            "Shortcut Ring, Bottom right: an action of a Logitech plugin", "Shortcut Ring, Bottom: “Generative Fill”, an action of a Logitech plugin",
            "Shortcut Ring, Bottom left: an action Scrollio does not know",
        ])
        XCTAssertEqual(ring.offers.first?.places.map(\.isEmpty), [true, true, true, true, true, true, false, true])
    }

    /// Nobody chose the ring an installation comes with. With any change all of it is somebody's.
    func testTheRingOfANewInstallationIsNotOffered() throws {
        let untouched = offers(RingFixture.asInstalled())
        XCTAssertTrue(untouched.offers.isEmpty)
        XCTAssertTrue(untouched.leftOut.isEmpty)

        let removed = offers(RingFixture.asInstalled([0: nil]))
        XCTAssertEqual(removed.offers.first?.places.map(\.action), ["", "", "", "custom::12:1310720", "openTarget", "custom::23:1179648", "custom::49:1310720", "openTarget"])
        XCTAssertEqual(removed.offers.first?.places[3].label?.name, "Lock Workstation")
        XCTAssertEqual(removed.leftOut, [
            "Shortcut Ring, Top right: “New Note”, which has several steps",
            "Shortcut Ring, Right: the folder “Explore AI”, which a ring in Scrollio cannot hold",
            "Shortcut Ring: your names for apps, files and web addresses, because Scrollio shows their own names",
        ])
        let changes: [Int: RingFixture.Place] = [
            3: RingFixture.keys(12, [.maskCommand, .maskControl], "Cmd+Ctrl+Q", name: "Lock"), 1: .macro("New Note", [.plain("a"), .plain("b")]),
            2: .folder("Explore AI", []), 5: RingFixture.keys(20, [.maskCommand, .maskShift], "Cmd+Shift+3", name: "Screenshot"),
        ]
        for (place, change) in changes {
            XCTAssertEqual(offers(RingFixture.asInstalled([place: change])).offers.count, 1, "place \(place)")
        }
        // Only the one for every app comes with an installation.
        let app = RingFixture.rings([RingFixture.stored("com.example.Notes", RingFixture.asInstalled())], apps: ["com.example.Notes": "/Applications/Notes.app"])
        XCTAssertEqual(app.offers(world: RingFixture.world).offers.count, 1)
    }

    func testTheRingsOfApps() throws {
        let one: [Int: RingFixture.Place] = [0: .plain("$DefaultMac___VolumeUp")]
        let rings = RingFixture.rings([
            RingFixture.stored("@_chromeextension", one, shown: "Google Chrome"), RingFixture.stored("@_photoshop", one, process: "com.adobe.Photoshop"),
            RingFixture.stored("com.example.Notes", one, shown: "Notes"), RingFixture.stored("com.example.Empty", [:]), RingFixture.stored("gone", one, shown: "Gone App"),
            RingFixture.stored("notes", one, shown: "Notes too"), RingFixture.stored(RingFixture.everyApp, one),
        ], apps: ["com.adobe.Photoshop": "/Applications/Adobe Photoshop.app", "com.example.Notes": "/Applications/Notes.app", "notes": "/Applications/Notes.app",
                  "com.example.Empty": "/Applications/Empty.app"])
        XCTAssertTrue(rings.hasRingForEveryApp)
        let (offers, leftOut) = rings.offers(world: RingFixture.world)
        XCTAssertEqual(offers.map(\.name), ["Shortcut Ring", "Adobe Photoshop › Shortcut Ring", "Notes › Shortcut Ring"])
        XCTAssertEqual(offers.map(\.id), ["", "/Applications/Adobe Photoshop.app", "/Applications/Notes.app"])
        XCTAssertEqual(leftOut, [
            "The ring of Gone App: Scrollio could not tell which app on this Mac it belongs to",
            "The ring of Google Chrome: Scrollio could not tell which app on this Mac it belongs to", "Notes has a second ring: only the first can come over",
        ])
        // An app that is gone since.
        var world = RingFixture.world
        world.appExists = { !$0.hasSuffix("Photoshop.app") }
        XCTAssertEqual(rings.offers(world: world).offers.count, 2)
        XCTAssertTrue(rings.offers(world: world).leftOut.contains("Adobe Photoshop: not on this Mac"))
    }

    /// The names Apps shows, not those of the files; and an app that is known not to be here.
    func testAppsAreNamedAsMacOSNamesThem() {
        let one: [Int: RingFixture.Place] = [0: .plain("$DefaultMac___Finder"), 1: .folder("More", [])]
        let rings = OptionsPlusRings([RingFixture.stored("com.apple.VoiceMemos", one), RingFixture.stored("com.example.Gone", one, shown: "Gone App")]) { names in
            names.names.contains("com.apple.VoiceMemos") ? .app(.init(path: "/System/Applications/VoiceMemos.app", bundleID: nil, name: "Voice Memos")) : .notHere
        }
        let (offers, leftOut) = rings.offers(world: RingFixture.world)
        XCTAssertEqual(offers.map(\.name), ["Voice Memos › Shortcut Ring"])
        XCTAssertEqual(leftOut, ["Gone App: not on this Mac", "Voice Memos › Shortcut Ring, Top right: the folder “More”, which a ring in Scrollio cannot hold"])
    }

    func testOddValuesArePassedOver() {
        let odd: [JSON] = [
            [:], ["layout": 1], ["layout": ["layoutModes": []]], ["layout": ["layoutModes": [["workspaces": [["pressPages": [["controls": "x"]]]]]]]],
        ]
        for profile in odd {
            let rings = RingFixture.rings([.init(application: RingFixture.everyApp, info: nil, profile: Fixture.data(profile))])
            XCTAssertEqual(rings.offers(world: RingFixture.world).leftOut, ["Shortcut Ring: could not be read"])
        }
        let controls: [Any] = [
            1, ["controlId": 8, "pressAction": "$DefaultMac___Finder"], ["controlId": -1, "pressAction": "$DefaultMac___Finder"], ["controlId": "1", "pressAction": "x"],
            ["controlId": 1, "pressAction": 5], ["controlId": 0, "pressAction": "$DefaultMac___VolumeUp"], ["controlId": 0, "pressAction": "$DefaultMac___VolumeDown"],
        ]
        let profile: JSON = ["layout": ["layoutModes": [["workspaces": [["pressPages": [["controls": controls]]]]]]] as JSON, "macroCommands": [3], "profileActions": "x"]
        let rings = RingFixture.rings([.init(application: RingFixture.everyApp, info: nil, profile: Fixture.data(profile))])
        XCTAssertEqual(rings.offers(world: RingFixture.world).offers.first?.places.map(\.action), ["volumeUp", "", "", "", "", "", "", ""])
    }

    /// The database's own slots of a ring are defaults nothing uses.
    func testTheUnusedSlotsOfTheDatabaseAreNoRing() throws {
        let slots = JSON(uniqueKeysWithValues: (408...415).map { ("c\($0)", Fixture.system("COPY")) })
        let document = try Fixture.document([Fixture.master3: ["c83": Fixture.system("COPY")], "radial-menu-virtual-device-10000000": slots.compactMapValues { $0 as? JSON }])
        XCTAssertEqual(document.mice.map(\.prefix), [Fixture.master3])
        XCTAssertTrue(document.rings.rings.isEmpty)
    }
}

final class OptionsPlusApplicationFinderTests: XCTestCase {

    private func finding(_ entry: OptionsPlusRings.Stored, _ change: (inout OptionsPlusApplicationFinder) -> Void) -> OptionsPlusRings.Finding? {
        var finder = OptionsPlusApplicationFinder()
        finder.identifier = { _ in nil }
        finder.hasProgram = { _, _ in false }
        finder.shownName = { _ in nil }
        change(&finder)
        guard case .application(_, let found)? = finder.rings([entry]).rings.first?.owner else { return nil }
        return found
    }

    private func find(_ entry: OptionsPlusRings.Stored, _ change: (inout OptionsPlusApplicationFinder) -> Void) -> OptionsPlusRings.Application? {
        guard case .app(let application)? = finding(entry, change) else { return nil }
        return application
    }

    private func entry(_ application: String, process: String? = nil, shown: String? = nil) -> OptionsPlusRings.Stored {
        return RingFixture.stored(application, [0: .plain("$DefaultMac___Finder")], process: process, shown: shown)
    }

    func testAnAppIsFoundByItsIdentifier() {
        let notes = OptionsPlusRings.Application(path: "/Applications/Notes.app", bundleID: "com.example.Notes")
        let asked = { (id: String) in id == "com.example.Notes" ? ["/Applications/Notes.app"] : [] }
        XCTAssertEqual(find(entry("com.example.Notes")) { $0.copies = asked }, notes)
        XCTAssertEqual(find(entry("some-folder", process: "com.example.Notes")) { $0.copies = asked }, notes)
        XCTAssertEqual(find(entry("@_notes", process: "com.example.Notes")) { $0.copies = asked }, notes)
        XCTAssertEqual(find(entry("com.example.notes")) { $0.copies = { _ in ["/Applications/Notes.app"] }; $0.identifier = { _ in "com.example.Notes" } }, notes, "as the app writes it")
        XCTAssertNil(find(entry("com.example.Other")) { $0.copies = asked })
    }

    func testOfSeveralAppsNoneIsGuessed() {
        XCTAssertNil(find(entry("notes")) { $0.installed = { ["/Applications/Notes.app", "/Applications/Old/Notes.app"] } })
        XCTAssertNil(find(entry("tool")) { $0.installed = { ["/Applications/A.app", "/Applications/B.app"] }; $0.hasProgram = { _, name in name == "tool" } })
    }

    /// Photoshop 2025 and 2026 share an identifier: the ring goes to the one macOS opens for it,
    /// and the sheet names it.
    func testOfSeveralCopiesItIsTheOneMacOSOpens() {
        let ring = RingFixture.stored("com.example.Paint", [0: .plain("$DefaultMac___Finder")])
        var finder = OptionsPlusApplicationFinder()
        finder.copies = { _ in ["/Applications/Paint 2026/Paint 2026.app", "/Applications/Paint 2025/Paint 2025.app"] }
        XCTAssertEqual(finder.rings([ring]).offers(world: RingFixture.world).offers.map(\.name), ["Paint 2026 › Shortcut Ring"])
    }

    /// Scrollio says that an app is not here only when it knows.
    func testAnAppThatIsNotHereIsToldFromOneThatIsUnclear() {
        XCTAssertEqual(finding(entry("com.example.Gone")) { _ in }, .notHere)
        XCTAssertEqual(finding(entry("draw.io")) { _ in }, .unclear)
        XCTAssertEqual(finding(entry("gone")) { _ in }, .unclear)
        XCTAssertEqual(finding(entry("@_gone", shown: "Gone")) { _ in }, .unclear)
    }

    func testWhatIsKnownToBeMissing() {
        func isMissing(_ path: String, _ there: String...) -> Bool {
            return OptionsPlusApplicationFinder.isKnownToBeMissing(path, homeDirectory: "/Users/me", exists: { there.contains($0) })
        }
        XCTAssertTrue(isMissing("/Applications/Gone.app"))
        XCTAssertFalse(isMissing("/Applications/Here.app", "/Applications/Here.app"))
        XCTAssertTrue(isMissing("/opt/tool"))
        XCTAssertTrue(isMissing("/Users/other/Plan.pdf"), "settings from another Mac")
        XCTAssertFalse(isMissing("/Users/other/Plan.pdf", "/Users/other"))
        // Not looked at: macOS could ask, and a disk can come back.
        for path in ["/Users/me/Documents/Plan.pdf", "/Users/me/Downloads/a.app", "/Volumes/Disk/a.pdf", "/Users/Shared/a.pdf"] { XCTAssertFalse(isMissing(path), path) }
    }

    func testAnAppIsFoundByItsNameAndItsProgram() {
        let installed = { ["/Applications/Blender 4.2.app", "/Applications/Visual Studio Code.app", "/Applications/Notes.app"] }
        XCTAssertEqual(find(entry("notes")) { $0.installed = installed }?.path, "/Applications/Notes.app")
        XCTAssertEqual(find(entry("blender 4.2")) { $0.installed = installed }?.path, "/Applications/Blender 4.2.app")
        XCTAssertEqual(find(entry("electron")) { $0.installed = installed; $0.hasProgram = { app, name in app.contains("Visual") && name == "electron" } }?.path,
                       "/Applications/Visual Studio Code.app")
        XCTAssertEqual(find(entry("code", shown: "Visual Studio Code")) { $0.installed = installed }?.path, "/Applications/Visual Studio Code.app")
        XCTAssertEqual(find(entry("@_notes", shown: "NOTES")) { $0.installed = installed }?.path, "/Applications/Notes.app", "a plugin's app by the name it shows")
        XCTAssertNil(find(entry("@_notes", shown: "Note")) { $0.installed = installed })
        XCTAssertNil(find(entry("@_notes", process: "com.example.Other", shown: "Notes")) { $0.installed = installed }, "it has another name")
        XCTAssertNil(find(entry("note")) { $0.installed = installed })
        XCTAssertNil(find(entry("x", process: "../Notes")) { $0.installed = installed })
    }

    /// macOS names Safari by its place on the system's own volume, not by the link in the
    /// Applications folder, and its icon and identifier may be looked at there.
    func testSafariIsFoundWhereMacOSHasIt() {
        let safari = "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"
        XCTAssertEqual(find(entry("com.apple.Safari")) { $0.copies = { _ in [safari] } }?.path, safari)
        XCTAssertTrue(OptionsPlusApplicationFinder.mayLook(at: safari))
        for path in ["/System/Volumes/Data/Users/someone/Documents/a.app", "/Users/someone/Documents/a.app",
                     "/System/Volumes/Preboot/Cryptexes/App/System/Applications/../../../../Data/a.app"] {
            XCTAssertFalse(OptionsPlusApplicationFinder.mayLook(at: path), path)
        }
    }

    func testNothingIsLookedUpUnderXCTest() {
        XCTAssertTrue(OptionsPlusApplicationFinder().installed().isEmpty)
        XCTAssertTrue(OptionsPlusApplicationFinder().copies("com.apple.Safari").isEmpty)
        XCTAssertTrue(OptionsPlusApplicationFinder.canBeAnIdentifier("com.apple.Safari"))
        for name in ["Notes", "a b.c", ".a", "a..b", ""] { XCTAssertFalse(OptionsPlusApplicationFinder.canBeAnIdentifier(name), name) }
        XCTAssertTrue(OptionsPlusApplicationFinder.installedApplications().contains("/System/Applications/Notes.app"))
        XCTAssertEqual(OptionsPlusApplicationFinder().shownName("/System/Applications/VoiceMemos.app"), "Voice Memos", "as Apps shows it")
        XCTAssertNil(OptionsPlusApplicationFinder().shownName("/Users/someone/Downloads/a.app"))
    }
}

extension OptionsPlusSample {

    /// A ring for every app, one of Music, and one of an app that is not on this Mac.
    static func rings() -> OptionsPlusRings {
        return RingFixture.rings([
            RingFixture.stored(RingFixture.everyApp, RingFixture.asInstalled([
                1: RingFixture.keys(14, [.maskCommand, .maskAlternate], "Cmd+Opt+E", name: "Merge Layers"), 4: RingFixture.open("https://example.com", name: "Example"),
            ])),
            RingFixture.stored("com.apple.Music", [
                0: .plain("$DefaultMac___VolumeUp"), 2: .plain("$DefaultMac___MediaNextTrack"), 4: .plain("$DefaultMac___VolumeDown"), 6: .plain("$DefaultMac___MediaPrevTrack"),
            ], shown: "Music"),
            RingFixture.stored("com.example.Gone", [0: .plain("$DefaultMac___VolumeUp")], shown: "Gone App"),
        ], apps: ["com.apple.Music": "/System/Applications/Music.app"])
    }

    /// Three rings, as the Welcome Guide and the sheet show them.
    static func offersForAPicture() -> [OptionsPlusRingOffer] {
        let offers = rings().offers(world: RingFixture.world).offers
        let notes = OptionsPlusRingOffer(
            application: .init(path: "/System/Applications/Notes.app", bundleID: "com.apple.Notes"),
            places: [ShortcutRingPlace(SystemShortcut.bold), .empty, ShortcutRingPlace(SystemShortcut.copy), .empty, ShortcutRingPlace(SystemShortcut.paste)]
                + [ShortcutRingPlace](repeating: .empty, count: 3),
            here: .another, isChosen: false
        )
        return offers + [notes]
    }

    /// `document`, and the rings above.
    static func documentWithRings() throws -> OptionsPlusDocument {
        var document = try self.document()
        document.rings = rings()
        return document
    }
}

final class OptionsPlusRingImportTests: XCTestCase {

    private var statusItem: ((Bool) -> Void)!

    override func setUp() {
        super.setUp()
        statusItem = StatusItemManager.setStatusItemVisible
        StatusItemManager.setStatusItemVisible = { _ in }
    }

    override func tearDown() {
        StatusItemManager.setStatusItemVisible = statusItem
        super.tearDown()
    }

    private let music = "/System/Applications/Music.app"
    private let everyApp = [
        "mediaPlayPause", "custom::14:1572864", "", "custom::12:1310720", "openTarget", "custom::23:1179648", "custom::49:1310720", "openTarget",
    ]

    private func bring(_ own: OwnSettings, rings: Set<String>? = nil) throws {
        let preview = try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil, rings: rings).get()
        _ = try own.center.importSettings(preview.merged).get()
    }

    private func app(_ own: OwnSettings) -> Application? {
        return own.options.application.applications.get(by: music)
    }

    func testRingsComeOverWithTheRest() throws {
        let own = try OwnSettings(for: self)
        let before = try own.settings()
        try bring(own)
        XCTAssertEqual(own.options.ring.places.map(\.action), everyApp)
        XCTAssertEqual(own.options.ring[1].label?.name, "Merge Layers")
        XCTAssertEqual(app(own)?.ownRingPlaces?.map(\.action), ["volumeUp", "", "mediaNextTrack", "", "volumeDown", "", "mediaPreviousTrack", ""])
        XCTAssertEqual(app(own)?.bundleID, "com.apple.Music")
        XCTAssertEqual(app(own)?.inherit, true, "it scrolls as before")
        XCTAssertEqual(own.options.buttons.binding.count, 1, "and the button")

        let after = try own.settings()
        try bring(own, rings: ["", music])
        XCTAssertEqual(try own.settings(), after, "a second time changes nothing")
        // "Restore…"
        let kept = try XCTUnwrap(own.center.keptBackups().last)
        _ = try own.center.importSettings(own.center.read(kept.url, from: .thisMac).get()).get()
        XCTAssertEqual(try own.settings(), before)
    }

    /// Nothing somebody set up here is replaced unasked.
    func testARingThatWasSetUpHereStaysUnlessItIsChosen() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""shortcutRingSettings":{"places":[{"action":"copy"}],"freezePointer":true},"applications":[{"path":"\#(music)","inherit":true,"#
            + #""thumbWheel":{"function":"zoom"},"ring":{"inherit":false,"places":[{"action":"paste"}],"freezePointer":true}}]"#)
        let preview = try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil).get()
        XCTAssertEqual(preview.rings.map(\.here), [.another, .another])
        XCTAssertEqual(preview.rings.map(\.isChosen), [false, false])
        try bring(own)
        XCTAssertEqual(own.options.ring[0].action, "copy")
        XCTAssertEqual(app(own)?.ownRingPlaces?[0].action, "paste")
        XCTAssertEqual(own.options.buttons.binding.count, 1, "the rest came over")

        try bring(own, rings: [music])
        XCTAssertEqual(own.options.ring[0].action, "copy")
        XCTAssertEqual(app(own)?.ownRingPlaces?[0].action, "volumeUp")
        XCTAssertEqual(app(own)?.ring?.freezePointer, true, "the switch is no part of what comes over")
        XCTAssertEqual(app(own)?.ownThumbWheelFunction, .zoom, "nor is the rest of the app")
        try bring(own, rings: [""])
        XCTAssertEqual(own.options.ring.places.map(\.action), everyApp)
        XCTAssertTrue(own.options.ring.freezePointer)
        XCTAssertEqual(try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil).get().rings.map(\.here), [.theSame, .theSame])
    }

    /// The ring Scrollio starts with is somebody's too once a button opens it.
    func testARingThatIsInUseIsNotReplacedUnasked() throws {
        let button = #"{"id":"00000000-0000-0000-0000-000000000001","triggerEvent":{"type":"mouse","code":5,"modifiers":0},"systemShortcutName":"shortcutRing","isEnabled":true,"createdAt":1}"#
        for settings in [#""buttonBindings":[\#(button)]"#, #""applications":[{"path":"/Applications/Notes.app","inherit":true,"buttons":{"binding":[\#(button)]}}]"#] {
            let own = try OwnSettings(for: self)
            try own.take(settings)
            let rings = try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil).get().rings
            XCTAssertEqual(rings.map(\.here), [.inUse, .nothingSet])
            XCTAssertEqual(rings.map(\.isChosen), [false, true])
            XCTAssertEqual(OptionsPlusRingText.note(for: rings[0]), "7 shortcuts. You already open a ring in Scrollio: select this one to replace it.")
            try bring(own)
            XCTAssertEqual(own.options.ring, .default)
        }
        // The button that comes with the import is no reason: nothing opens the ring yet.
        let own = try OwnSettings(for: self)
        var document = try Fixture.document([Fixture.master3S: ["c82": Fixture.middle, "c195": Fixture.ring]])
        document.rings = OptionsPlusSample.rings()
        XCTAssertEqual(try own.center.previewOptionsPlus(document, mouse: nil).get().rings.map(\.isChosen), [true, true])
    }

    /// A ring an app keeps while it uses the general one was set up too.
    func testAKeptRingOfAnAppIsNotReplacedUnasked() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""applications":[{"path":"\#(music)","inherit":true,"ring":{"inherit":true,"places":[{"action":"paste"}]}}]"#)
        let rings = try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil).get().rings
        XCTAssertEqual(rings.map(\.here), [.nothingSet, .another])
        XCTAssertEqual(rings.map(\.isChosen), [true, false])
        try bring(own, rings: [music])
        XCTAssertEqual(app(own)?.usesGeneralRing, false, "chosen, it is in use")
    }

    func testEachOfTheTwoStoresIsEnough() throws {
        let own = try OwnSettings(for: self)
        let onlyRings = try OptionsPlusDocument.joined(.failure(.notFound), with: OptionsPlusSample.rings()).get()
        let preview = try own.center.previewOptionsPlus(onlyRings, mouse: nil).get()
        XCTAssertTrue(preview.mice.isEmpty)
        XCTAssertEqual(preview.rings.count, 2)
        XCTAssertFalse(preview.leftOut.contains { $0.contains("Logi Options+") })
        let unreadable = try OptionsPlusDocument.joined(.failure(.notUnderstood), with: OptionsPlusSample.rings()).get()
        XCTAssertEqual(try own.center.previewOptionsPlus(unreadable, mouse: nil).get().leftOut.last,
                       "Scrollio does not understand the settings this version of Logi Options+ keeps.")

        guard case .failure(.notFound) = OptionsPlusDocument.joined(.failure(.notFound), with: OptionsPlusRings()) else { return XCTFail("neither is there") }
        let untouched = RingFixture.rings([RingFixture.stored(RingFixture.everyApp, RingFixture.asInstalled())])
        func problem(_ problem: OptionsPlusProblem) throws -> OptionsPlusProblem? {
            let document = try OptionsPlusDocument.joined(.failure(problem), with: untouched).get()
            guard case .failure(let answer) = own.center.previewOptionsPlus(document, mouse: nil) else { return nil }
            return answer
        }
        XCTAssertEqual(try problem(.notFound), .nothingToBring)
        XCTAssertEqual(try problem(.cannotRead("x")), .cannotRead("x"))
    }

    /// The button that opens the ring comes over, and nobody knows what the ring held.
    func testARingThatIsNowhereIsNamed() throws {
        let own = try OwnSettings(for: self)
        var document = try Fixture.document([Fixture.master3S: ["c82": Fixture.middle, "c195": Fixture.ring]])
        let line = "The contents of the Actions Ring: Scrollio did not find them on this Mac"
        XCTAssertEqual(try own.center.previewOptionsPlus(document, mouse: nil).get().leftOut, [line])
        document.rings = RingFixture.rings([RingFixture.stored(RingFixture.everyApp, RingFixture.asInstalled())])
        XCTAssertEqual(try own.center.previewOptionsPlus(document, mouse: nil).get().leftOut, [
            "The contents of the Actions Ring: they are the ones Logi Options+ came with. Scrollio starts with a ring of its own, and you can change it under Shortcut Ring.",
        ])
        // Only with a button that opens it.
        document = try Fixture.document([Fixture.master3S: ["c83": Fixture.system("COPY")]])
        document.rings = RingFixture.rings([RingFixture.stored(RingFixture.everyApp, RingFixture.asInstalled())])
        XCTAssertEqual(try own.center.previewOptionsPlus(document, mouse: nil).get().leftOut, [])
    }

    func testTheLogNamesNoAppAndNoAddress() throws {
        let own = try OwnSettings(for: self)
        try bring(own)
        XCTAssertTrue(own.logLines.contains { $0.contains("2 rings") }, own.logLines.joined(separator: "\n"))
        for word in ["Music", "Gone", "example", "Merge", "/"] {
            XCTAssertFalse(own.logLines.contains { $0.contains(word) }, word)
        }
    }

    // MARK: The sheet

    private func sheet(_ own: OwnSettings, _ document: OptionsPlusDocument) throws -> SettingsImportSheetViewController {
        let sheet = SettingsImportSheetViewController(content: .optionsPlus(try own.center.previewOptionsPlus(document, mouse: nil).get()))
        _ = sheet.view
        return sheet
    }

    func testTheSheetShowsEachRing() throws {
        let own = try OwnSettings(for: self)
        try own.take(#""applications":[{"path":"\#(music)","inherit":true,"ring":{"inherit":false,"places":[{"action":"paste"}]}}]"#)
        let sheet = try sheet(own, OptionsPlusSample.documentWithRings())
        XCTAssertEqual(sheet.ringsTitleLabel?.stringValue, "Rings")
        XCTAssertEqual(sheet.ringRows.map(\.titleLabel.stringValue), ["Shortcut Ring", "Music › Shortcut Ring"])
        XCTAssertEqual(sheet.ringRows.map(\.noteLabel.stringValue), [
            "7 shortcuts. Replaces the ring Scrollio starts with.", "4 shortcuts. You set up this ring in Scrollio: select it to replace yours.",
        ])
        XCTAssertEqual(sheet.ringRows.map(\.isChosen), [true, false])
        XCTAssertEqual(sheet.ringRows[1].picture.toolTip, "Top: Volume Up\nRight: Next Track\nBottom: Volume Down\nLeft: Previous Track")
        XCTAssertEqual(sheet.ringRows[0].checkBox.accessibilityLabel(), "Shortcut Ring, 7 shortcuts. Replaces the ring Scrollio starts with.")
        XCTAssertEqual(sheet.leftOutList?.string.components(separatedBy: "\n"), [
            "Shortcut Ring, Right: the folder “Explore AI”, which a ring in Scrollio cannot hold", "The ring of Gone App: Scrollio could not tell which app on this Mac it belongs to",
        ])
        XCTAssertEqual(sheet.launchHintLabel?.stringValue, "Each starts when its button is pressed or its place in a ring is chosen. Import them only if you know what they do.")
        XCTAssertTrue(sheet.furtherNoteLabels.map(\.stringValue).contains("Nothing opens the ring yet: choose a button or key under Shortcut Ring."))
        XCTAssertEqual(sheet.launchTitleLabel?.stringValue, "2 actions open an app, a file or a web address")
        XCTAssertEqual(sheet.launchList?.string.components(separatedBy: "\n"), [
            "Shortcut Ring, Bottom: opens the address https://example.com", "Shortcut Ring, Top left: opens the app Finder",
        ])
        let fonts = [0, 70].compactMap { sheet.launchList?.textStorage?.attribute(.font, at: $0, effectiveRange: nil) as? NSFont }
        XCTAssertEqual(fonts.map(\.isFixedPitch), [true, false], "an address as it is written, an app by its name")
        // What the buttons do, the rings, what opens something, what stays behind.
        let boxes = [sheet.actionList, sheet.ringRows.first, sheet.launchList, sheet.leftOutList].compactMap { view in
            view.map { $0.convert($0.bounds, to: sheet.middleScrollView?.documentView).minY }
        }
        XCTAssertEqual(boxes.count, 4)
        XCTAssertEqual(boxes, sheet.middleScrollView?.documentView?.isFlipped == true ? boxes.sorted() : boxes.sorted(by: >))
        XCTAssertTrue(sheet.noteLabel?.stringValue.hasPrefix("Buttons, gestures, values and the rings you select replace the ones here.") == true)
        XCTAssertEqual(sheet.closeButton.keyEquivalent, "\r", "an import takes a click")
        XCTAssertFalse(sheet.view.hasAmbiguousLayout)

        // A check box changes what is imported, and not how the sheet looks.
        let height = sheet.preferredContentSize.height
        sheet.ringRows[1].checkBox.performClick(nil)
        XCTAssertEqual(sheet.chosenRings, ["", music])
        XCTAssertEqual(sheet.preferredContentSize.height, height)
        XCTAssertEqual(sheet.importButton?.isEnabled, true)
        sheet.ringRows.forEach { $0.checkBox.performClick(nil) }
        XCTAssertEqual(sheet.importButton?.isEnabled, true, "the button's action is left")
    }

    /// The box speaks of a script or a shortcut only when one would run.
    func testTheBoxAboutOpeningSaysWhatIsTrue() {
        func title(_ targets: (String, OpenTargetKind)...) -> String {
            let trigger = RecordedEvent(type: .mouse, code: 5, modifiers: 0, deviceFilter: nil)
            return SettingsFileText.openTitle(of: targets.map { path, kind in
                SettingsFile.LaunchAction(trigger: trigger, target: .init(path: path, bundleID: nil, arguments: "", kind: kind), applicationPath: nil)
            })
        }
        XCTAssertEqual(title(("/Applications/Notes.app", .application)), "1 action opens an app or a file")
        XCTAssertEqual(title(("/a/Plan.pdf", .file), ("https://example.com", .url)), "2 actions open an app, a file or a web address")
        XCTAssertEqual(title(("/a/sync.command", .file)), "1 action opens an app or a file, or runs a script")
        XCTAssertEqual(title(("shortcuts://run-shortcut?name=x", .url)), "1 action opens an app, a file or an address, or runs a script or a shortcut")
        XCTAssertEqual(title(("/a/sync.sh", .file)), "1 action opens an app or a file", "it opens in an editor")
    }

    /// An app outside the Applications folders keeps its path: its name alone would hide it.
    func testAnAppIsNamedAndAnythingElseShownInFull() {
        func line(_ path: String, _ kind: OpenTargetKind, in application: String? = nil) -> (text: String, isPath: Bool) {
            let trigger = RecordedEvent(type: .mouse, code: 5, modifiers: 0, deviceFilter: nil)
            let action = SettingsFile.LaunchAction(trigger: trigger, target: .init(path: path, bundleID: nil, arguments: "", kind: kind), applicationPath: application, ringPlace: 0)
            return SettingsFileText.openLine(for: action, names: ["/Applications/A.app": "Shown Name"])
        }
        XCTAssertTrue(line("/System/Applications/VoiceMemos.app", .application, in: "/Applications/A.app") == ("Shown Name › Shortcut Ring, Top: opens the app Voice Memos", false))
        XCTAssertTrue(line("/Users/someone/Downloads/Notes.app", .application) == ("Shortcut Ring, Top: opens the app /Users/someone/Downloads/Notes.app", true))
        XCTAssertTrue(line("/a/sync.command", .file) == ("Shortcut Ring, Top: opens the file /a/sync.command", true))
    }

    /// With the keyboard on a check box below the fold, its line comes into sight.
    func testACheckBoxThatGetsTheKeyboardIsInSight() throws {
        let own = try OwnSettings(for: self)
        let sheet = SettingsImportSheetViewController(content: .optionsPlus(try own.center.previewOptionsPlus(OptionsPlusSample.documentWithRings(), mouse: nil).get()))
        sheet.maximumHeight = 420
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 420), styleMask: [.titled], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentViewController = sheet
        window.layoutIfNeeded()
        let scroll = try XCTUnwrap(sheet.middleScrollView)
        func isInSight(_ row: NSView) -> Bool {
            return scroll.documentVisibleRect.insetBy(dx: -1, dy: -1).contains(row.convert(row.bounds, to: scroll.documentView))
        }
        XCTAssertFalse(sheet.ringRows.allSatisfy(isInSight), "the sheet is too low for all of them")
        for row in sheet.ringRows + sheet.ringRows.reversed() {
            _ = row.checkBox.becomeFirstResponder()
            XCTAssertTrue(isInSight(row), row.offer.name)
        }
    }

    /// The note is there only while nothing opens the ring once the import is done.
    func testTheSheetSaysWhenNothingOpensTheRing() throws {
        func opens(_ own: OwnSettings, _ slots: JSON) throws -> Bool {
            var document = try Fixture.document([Fixture.master3S: slots])
            document.rings = OptionsPlusSample.rings()
            let preview = try own.center.previewOptionsPlus(document, mouse: nil).get()
            let sheet = try sheet(own, document)
            XCTAssertEqual(sheet.furtherNoteLabels.contains { $0.stringValue.hasPrefix("Nothing opens the ring yet") }, !preview.opensTheRing)
            return preview.opensTheRing
        }
        let copy: JSON = ["c83": Fixture.system("COPY")]
        let empty = try OwnSettings(for: self)
        XCTAssertFalse(try opens(empty, copy))
        XCTAssertFalse(empty.center.somethingOpensTheRing)
        XCTAssertTrue(try opens(empty, ["c82": Fixture.middle, "c195": Fixture.ring]), "the button comes with the rings")
        let button = #"{"id":"00000000-0000-0000-0000-000000000001","triggerEvent":{"type":"mouse","code":5,"modifiers":0},"systemShortcutName":"shortcutRing","isEnabled":true,"createdAt":1}"#
        let here = try OwnSettings(for: self)
        try here.take(#""buttonBindings":[\#(button)]"#)
        XCTAssertTrue(try opens(here, copy))
        XCTAssertTrue(here.center.somethingOpensTheRing)
        let inAnApp = try OwnSettings(for: self)
        try inAnApp.take(#""applications":[{"path":"\#(music)","inherit":true,"buttons":{"binding":[\#(button)]}}]"#)
        XCTAssertTrue(try opens(inAnApp, copy))
        // Without rings there is nothing to say about one.
        XCTAssertFalse(try sheet(empty, OptionsPlusSample.document()).furtherNoteLabels.contains { $0.stringValue.hasPrefix("Nothing opens") })
    }

    func testASheetWithOnlyRings() throws {
        let own = try OwnSettings(for: self)
        let sheet = try sheet(own, OptionsPlusDocument(rings: OptionsPlusSample.rings(), without: .notFound))
        XCTAssertEqual(sheet.titleLabel.stringValue, "Bring over these settings from Logi Options+?")
        XCTAssertEqual(sheet.detailLabel.stringValue, "Nothing in Logi Options+ is changed.")
        XCTAssertTrue(sheet.itemLabels.isEmpty)
        XCTAssertEqual(sheet.importButton?.isEnabled, true)
        sheet.ringRows.forEach { $0.checkBox.performClick(nil) }
        XCTAssertEqual(sheet.importButton?.isEnabled, false, "nothing is chosen")
        sheet.ringRows[0].checkBox.performClick(nil)
        XCTAssertEqual(sheet.importButton?.isEnabled, true)
    }
}

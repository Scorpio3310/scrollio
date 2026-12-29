//
//  LogiOptionsPlusStore.swift
//  Scrollio
//
//  Reads the settings Logi Options+ keeps on this Mac, for General › Settings from Logi
//  Options+ and the Welcome Guide's step for them. With `LogiOptionsPlusRingStore.swift`, which
//  reads what the Actions Ring holds, the only files that know where they are and that open
//  them; what they mean is in `Scrollio/Options/OptionsPlusDocument.swift`,
//  `OptionsPlusImport.swift` and `OptionsPlusRings.swift`.
//
//  What is there: `settings.db` in ~/Library/Application Support/LogiOptionsPlus, an SQLite
//  database. Its table `data` has one row, and the row's `file` is one JSON document with
//  every setting. Options+ keeps the database open in WAL mode, so the newest state is mostly
//  in `settings.db-wal` beside it: without that file the document is an old one or missing.
//
//  It is read from a copy, never from the original. SQLite maps a database's `-shm` file and
//  takes locks in it even for a read-only connection, and Options+'s agent may be writing.
//  So the two files are read as plain files (never the `-shm`), written to a folder of their
//  own that only this user can open, opened there, and deleted. Nothing of Options+'s is
//  written, locked or changed.
//
//  Two files cannot be read in one moment. When one of them changed meanwhile both are read
//  again, three times at most; then what was read is used as it is, because SQLite leaves
//  out a half-written end of a `-wal` (its frames have checksums) and a document that is no
//  JSON is not used at all.
//
//  The files are another program's, so they are checked as a settings file is: regular files
//  only (no link is followed, a named pipe holds nobody up), a limit for each, one fixed
//  query that ends after a limited number of steps and two seconds, a limit for the document
//  and for how deeply it is nested, and nothing in the database's own schema is trusted:
//  `data` has to be a table that only stores what it gives. (A view, or a column that is
//  computed, runs what the file says, and a single step of it can take any time.)
//
//  Under XCTest there is no folder (`live`), so nothing of the Mac the tests run on is read.
//

import Foundation
import SQLite3

struct LogiOptionsPlusStore {

    /// The most `settings.db` and `settings.db-wal` may have, each. A real one has 100 to
    /// 300 KB.
    static let maximumDatabaseSize = 64 * 1024 * 1024
    /// The most the document may have. A real one has 100 to 300 KB.
    static let maximumDocumentSize = 16 * 1024 * 1024
    /// How many steps of SQLite's machine the query may take. Reading one row takes a few
    /// dozen.
    static let maximumQuerySteps = 1_000_000
    /// After how many of them the steps and the time are looked at.
    private static let stepsBetweenLooks = 1000

    /// How long the queries of one `document()` may take, in seconds. A seam: a test gives none.
    var maximumQueryTime: TimeInterval = 2
    /// Options+'s folder; nil: none, nothing is there.
    var folder: URL?
    /// Where the copy is made, in a folder of its own.
    var temporaryFolder: URL = FileManager.default.temporaryDirectory
    /// Called between the first and the second file. A seam: a test changes the store there.
    var beforeSecondFile: () -> Void = {}

    /// The store of the user's own Logi Options+; none under XCTest.
    static var live: LogiOptionsPlusStore {
        guard !AppRuntime.isRunningXCTest,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return LogiOptionsPlusStore(folder: nil)
        }
        return LogiOptionsPlusStore(folder: support.appendingPathComponent("LogiOptionsPlus", isDirectory: true))
    }

    private static let databaseName = "settings.db"
    private static let logName = "settings.db-wal"

    /// Options+ keeps settings on this Mac: `settings.db` is a regular file. One `lstat`.
    var isThere: Bool {
        guard let folder else { return false }
        var info = stat()
        return lstat(folder.appendingPathComponent(Self.databaseName).path, &info) == 0 && info.st_mode & S_IFMT == S_IFREG
    }

    // MARK: - The document

    /// The newest JSON document of the store, a JSON object. Takes up to a tenth of a second
    /// (SQLite reads the `-wal` in): not for the main thread.
    func document() -> Result<Data, OptionsPlusProblem> {
        guard let folder, isThere else { return .failure(.notFound) }
        let end = ProcessInfo.processInfo.systemUptime + maximumQueryTime
        let first = readDocument(in: folder, until: end)
        // One more try for a copy that was taken in the middle of a write.
        guard case .failure(.notUnderstood) = first else { return first }
        return readDocument(in: folder, until: end)
    }

    /// `end`: the system's uptime at which the queries stop.
    private func readDocument(in folder: URL, until end: TimeInterval) -> Result<Data, OptionsPlusProblem> {
        do {
            let files = try readFiles(in: folder)
            let copy = temporaryFolder.appendingPathComponent("Scrollio-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: copy) }
            do {
                try FileManager.default.createDirectory(
                    at: copy, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700]
                )
                try files.database.write(to: copy.appendingPathComponent(Self.databaseName))
                try files.log?.write(to: copy.appendingPathComponent(Self.logName))
            } catch {
                return .failure(.cannotRead(error.localizedDescription))
            }
            let document = try Self.query(copy.appendingPathComponent(Self.databaseName), until: end)
            guard OptionsPlusDocument.json(document) != nil else { return .failure(.notUnderstood) }
            return .success(document)
        } catch {
            return .failure(error as? OptionsPlusProblem ?? .cannotRead(error.localizedDescription))
        }
    }

    // MARK: - The two files

    /// What says that a file is still the one that was read: its size and date, and its first
    /// 32 bytes, which hold SQLite's change counter in the database and the salts in the
    /// `-wal`.
    struct Stamp: Equatable {
        let size: off_t
        let seconds: Int
        let nanoseconds: Int
        let head: Data
    }

    private func readFiles(in folder: URL) throws -> (database: Data, log: Data?) {
        let database = folder.appendingPathComponent(Self.databaseName)
        let log = folder.appendingPathComponent(Self.logName)
        var read: (database: Data, log: Data?)
        var tries = 0
        repeat {
            tries += 1
            guard let first = try Self.read(database) else { throw OptionsPlusProblem.notFound }
            guard !first.data.isEmpty else { throw OptionsPlusProblem.cannotRead("") }
            beforeSecondFile()
            // (None after a clean quit of Options+: everything is in the database then.)
            let second = try Self.read(log)
            read = (first.data, second?.data)
            let now = (try Self.read(database, headOnly: true)?.stamp, try Self.read(log, headOnly: true)?.stamp)
            if now == (first.stamp, second?.stamp) { break }
        } while tries < 3
        return read
    }

    /// The file at `url` (`headOnly`: its first 32 bytes) with its stamp; nil when nothing is
    /// there. It is opened without following a link and without waiting, and then asked what
    /// it is. One with more than `maximumSize` bytes is not read. (The ring's files too.)
    static func read(
        _ url: URL, maximumSize: Int = maximumDatabaseSize, headOnly: Bool = false
    ) throws -> (data: Data, stamp: Stamp)? {
        func failed() -> OptionsPlusProblem {
            return .cannotRead(NSError(domain: NSPOSIXErrorDomain, code: Int(errno)).localizedDescription)
        }
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else {
            if errno == ENOENT { return nil }
            throw failed()
        }
        let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0 else { throw failed() }
        guard info.st_mode & S_IFMT == S_IFREG, info.st_size <= off_t(maximumSize) else {
            throw OptionsPlusProblem.cannotRead("")
        }
        let limit = headOnly ? 32 : maximumSize + 1
        let data = try handle.read(upToCount: limit) ?? Data()
        guard data.count <= maximumSize else { throw OptionsPlusProblem.cannotRead("") }
        let stamp = Stamp(
            size: info.st_size, seconds: info.st_mtimespec.tv_sec, nanoseconds: info.st_mtimespec.tv_nsec,
            head: Data(data.prefix(32))
        )
        return (data, stamp)
    }

    // MARK: - The query

    /// What the queries may still take.
    private final class Budget {
        private var steps = LogiOptionsPlusStore.maximumQuerySteps
        private let end: TimeInterval

        init(until end: TimeInterval) {
            self.end = end
        }

        func isSpent(after count: Int) -> Bool {
            steps -= count
            return steps <= 0 || ProcessInfo.processInfo.systemUptime >= end
        }
    }

    /// The document in the copy at `database`, which SQLite may write to (it takes the `-wal`
    /// in).
    private static func query(_ database: URL, until end: TimeInterval) throws -> Data {
        var connection: OpaquePointer?
        // (Closed last, and the budget is there as long as SQLite may ask.)
        let budget = Budget(until: end)
        defer {
            sqlite3_close_v2(connection)
            withExtendedLifetime(budget) {}
        }
        guard sqlite3_open_v2(database.path, &connection, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let connection else {
            throw OptionsPlusProblem.cannotRead("")
        }
        sqlite3_limit(connection, SQLITE_LIMIT_LENGTH, Int32(maximumDocumentSize + 1024))
        sqlite3_progress_handler(connection, Int32(stepsBetweenLooks), { budget in
            let budget = budget.map { Unmanaged<Budget>.fromOpaque($0).takeUnretainedValue() }
            return budget?.isSpent(after: LogiOptionsPlusStore.stepsBetweenLooks) == false ? 0 : 1
        }, Unmanaged.passUnretained(budget).toOpaque())
        sqlite3_exec(connection, "PRAGMA trusted_schema=OFF", nil, nil, nil)

        // What `data` is, before anything is asked of it: a table (SQLite keeps the statement
        // that makes one, and it begins so for no view and no virtual table), and none of its
        // columns is computed.
        let isTable = "SELECT 1 FROM sqlite_master WHERE name = 'data' COLLATE NOCASE AND type = 'table' AND sql LIKE 'CREATE TABLE %'"
        guard try firstRow(of: isTable, in: connection, { _ in true }) == true,
              try firstRow(of: "SELECT 1 FROM pragma_table_xinfo('data') WHERE hidden <> 0", in: connection, { _ in true }) == nil else {
            throw OptionsPlusProblem.notUnderstood
        }
        let document = try firstRow(of: "SELECT file FROM data ORDER BY _id DESC LIMIT 1", in: connection) { statement -> Data in
            let count = Int(sqlite3_column_bytes(statement, 0))
            guard count > 0, count <= maximumDocumentSize, let bytes = sqlite3_column_blob(statement, 0) else {
                throw OptionsPlusProblem.notUnderstood
            }
            return Data(bytes: bytes, count: count)
        }
        // A table without a row: Options+ has stored nothing yet.
        guard let document else { throw OptionsPlusProblem.nothingToBring }
        return document
    }

    /// What `read` makes of the first row `query` gives; nil when it gives none.
    private static func firstRow<Value>(
        of query: String, in connection: OpaquePointer, _ read: (OpaquePointer?) throws -> Value
    ) throws -> Value? {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(connection, query, -1, &statement, nil) == SQLITE_OK else {
            throw OptionsPlusProblem.notUnderstood
        }
        switch sqlite3_step(statement) {
        case SQLITE_ROW: return try read(statement)
        case SQLITE_DONE: return nil
        default: throw OptionsPlusProblem.notUnderstood
        }
    }
}

// MARK: - For the rest of the app

extension LogiCenter {

    /// Logi Options+ keeps settings on this Mac (whether it is still installed or not), or what
    /// its Actions Ring holds. One look at one file, and at one folder.
    static var hasOptionsPlusSettings: Bool {
        return LogiOptionsPlusStore.live.isThere || LogiOptionsPlusRingStore.live.isThere
    }

    /// The JSON document with the settings of Logi Options+. Never on the main thread, which
    /// serves the event taps.
    static func optionsPlusDocument() -> Result<Data, OptionsPlusProblem> {
        dispatchPrecondition(condition: .notOnQueue(.main))
        return LogiOptionsPlusStore.live.document()
    }

    /// The files with what the Actions Ring of Logi Options+ holds, the ring for every app and
    /// those of single apps; none when there are none. Never on the main thread.
    static func optionsPlusRings() -> [OptionsPlusRings.Stored] {
        dispatchPrecondition(condition: .notOnQueue(.main))
        return LogiOptionsPlusRingStore.live.rings()
    }

    /// The code Scrollio stores a button under that Logi Options+ calls by its control id
    /// (195: the gesture button). The Logitech code, also for middle, back and forward: it
    /// is the button's over Bluetooth and over a receiver. Nil for the left and the right
    /// button, which no action takes, and for what is no control id.
    static func code(ofControl id: Int) -> UInt16? {
        guard let control = UInt16(exactly: id), control > 0, control != 80, control != 81 else { return nil }
        return LogiCIDDirectory.toScrollioCode(control)
    }
}

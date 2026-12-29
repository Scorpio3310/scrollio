//
//  LogiOptionsPlusRingStore.swift
//  Scrollio
//
//  Reads what the Actions Ring of Logi Options+ holds on this Mac, for the same import as
//  `LogiOptionsPlusStore.swift`. It is not in the database that file reads but with another
//  program of Logitech's, Logi Plugin Service, in plain files:
//
//      ~/Library/Application Support/Logi/LogiPluginService/Applications/Loupedeck72/
//          @_defaultmac/                     the ring for every app
//          com.example.Notes/                the ring of one app
//              ApplicationInfo.json          its names, and which profile is in use
//              Profiles/<id>/ProfileInfo.json    the ring
//              Profiles/<id>/ActionIcons/…       Logitech's icons: never opened
//
//  (The database has eight slots of a "radial-menu-virtual-device" too. They are defaults that
//  nothing uses, not the ring anybody sees, and are never read as one.)
//
//  Only read, as plain files, and nothing is locked. The service may be writing one: a file
//  that changed meanwhile, or that is no whole JSON object, is read again, three times at
//  most. The files are another program's: regular files and real folders only (no link is
//  followed), a limit for each file, for all of them together and for the number of apps, and
//  the limit of `OptionsPlusDocument.json` for how deeply one is nested. What cannot be read
//  is handed on as that, so that the sheet can name it. Nothing here goes into a log.
//
//  Under XCTest there is no folder (`live`), so nothing of the Mac the tests run on is read.
//

import Foundation

struct LogiOptionsPlusRingStore {

    /// The most one file may have. A real ring has about 50 KB.
    static let maximumFileSize = 8 * 1024 * 1024
    /// The most all files may have together.
    static let maximumTotalSize = 64 * 1024 * 1024
    /// The most folders that are looked at, of apps and of one app's profiles.
    static let maximumFolders = 500

    /// The folder with a folder for each app; nil: none, nothing is there.
    var folder: URL?
    /// Called before a file is read again. A seam: a test finishes writing there.
    var beforeNextTry: () -> Void = { Thread.sleep(forTimeInterval: 0.05) }

    /// The store of the user's own Logi Options+; none under XCTest.
    static var live: LogiOptionsPlusRingStore {
        guard !AppRuntime.isRunningXCTest,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return LogiOptionsPlusRingStore(folder: nil)
        }
        return LogiOptionsPlusRingStore(
            folder: support.appendingPathComponent("Logi/LogiPluginService/Applications/Loupedeck72", isDirectory: true)
        )
    }

    private static let infoName = "ApplicationInfo.json"
    private static let profilesName = "Profiles"
    private static let profileName = "ProfileInfo.json"

    /// There is a folder with rings. One `lstat`.
    var isThere: Bool {
        return folder.map(Self.isFolder) ?? false
    }

    /// Every app's files, by the name of its folder. Not for the main thread.
    func rings() -> [OptionsPlusRings.Stored] {
        guard let folder, isThere else { return [] }
        // (What cannot be looked into is said, not taken for empty.)
        guard Self.canList(folder) else { return [.init(application: OptionsPlusRings.everyApp, info: nil, profile: nil)] }
        var left = Self.maximumTotalSize
        return Self.folders(in: folder).compactMap { name in
            let application = folder.appendingPathComponent(name, isDirectory: true)
            let profiles = application.appendingPathComponent(Self.profilesName, isDirectory: true)
            guard Self.canList(application), !Self.isThere(profiles) || Self.canList(profiles) else {
                return .init(application: name, info: nil, profile: nil)
            }
            let all = Self.isThere(profiles) ? Self.folders(in: profiles) : []
            guard !all.isEmpty else { return nil }
            let info = file(application.appendingPathComponent(Self.infoName), left: &left)
            // The profile in use: the one the app names, else its only one. Of several without
            // a name none is guessed.
            let named = info.flatMap(OptionsPlusDocument.json)?["defaultProfileName"] as? String
            let chosen = named.flatMap { all.contains($0) ? $0 : nil } ?? (all.count == 1 ? all[0] : nil)
            let profile = chosen.flatMap { id in
                file(profiles.appendingPathComponent(id, isDirectory: true).appendingPathComponent(Self.profileName), left: &left)
            }
            return OptionsPlusRings.Stored(application: name, info: info, profile: profile)
        }
    }

    // MARK: - Files and folders

    private static func isFolder(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
    }

    private static func isThere(_ url: URL) -> Bool {
        var info = stat()
        return lstat(url.path, &info) == 0
    }

    /// A real folder whose content can be read.
    private static func canList(_ url: URL) -> Bool {
        return isFolder(url) && access(url.path, R_OK | X_OK) == 0
    }

    /// The names of the real folders in `folder`, in a fixed order.
    private static func folders(in folder: URL) -> [String] {
        guard let entries = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: nil, options: [.skipsSubdirectoryDescendants, .skipsHiddenFiles]
        ) else { return [] }
        var names: [String] = []
        var looked = 0
        for case let entry as URL in entries {
            looked += 1
            guard looked <= maximumFolders else { break }
            if isFolder(entry) { names.append(entry.lastPathComponent) }
        }
        return names.sorted()
    }

    /// The JSON object in the file at `url`, as its bytes; nil when there is none that can be
    /// read, or when `left` bytes are not enough for it.
    private func file(_ url: URL, left: inout Int) -> Data? {
        for attempt in 0..<3 {
            if attempt > 0 { beforeNextTry() }
            let limit = min(Self.maximumFileSize, left)
            guard let read = try? LogiOptionsPlusStore.read(url, maximumSize: limit) else { return nil }
            let now = (try? LogiOptionsPlusStore.read(url, maximumSize: limit, headOnly: true))?.stamp
            let data = Self.withoutByteOrderMark(read.data)
            guard now == read.stamp, OptionsPlusDocument.json(data) != nil else { continue }
            left -= data.count
            return data
        }
        return nil
    }

    /// (The service writes one in front of its other files.)
    private static func withoutByteOrderMark(_ data: Data) -> Data {
        return data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
    }
}

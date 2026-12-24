//
//  ApplicationIdentity.swift
//  Scrollio
//  Which app an entry of the per-app list belongs to, also after the app has moved.
//
//  An entry is stored under a path: the app's bundle (chosen in Finder) or its program (a
//  running app). Some apps put every update into a new folder (Autodesk Fusion:
//  ~/Library/Application Support/Autodesk/webdeploy/production/<hash>/Autodesk Fusion.app),
//  and with the path alone their settings were lost with each update. So an entry also
//  remembers the app's bundle identifier ("bundleID"), and a running app is found
//  (`EnhanceArray.entry(bundlePath:executablePath:bundleID:)`, the one lookup of the scroll
//  engine, the buttons, the gestures, the ring, the thumb wheel and the menu bar):
//
//  1. by the path of its bundle, then of its program, as ever: a path always comes first,
//     so two copies that each have an entry keep their own settings;
//  2. else by its identifier and the file name of its bundle, both: Xcode.app and
//     Xcode-beta.app share an identifier, "Blender 4.2.app" and "Blender 5.0.app" too, and
//     stay apart. Of several such entries the last one counts, as of two of one path, and
//     one stored at an app that only starts the real one (`launchers`) after all others.
//
//  Whether the stored path still exists does not matter: old versions of Fusion often stay
//  on disk. The stored path is never changed; it is the entry's name everywhere else.
//
//  The identifier comes from macOS's own list of running apps (`ApplicationIdentityWatch`),
//  from the bundle when an app is chosen in Finder and, for an entry from before that has
//  none, once from the bundle at its stored path (`readMissing`: at launch and after an
//  import, off the main thread). What is stored is what the app calls itself.
//

import Cocoa

enum ApplicationIdentity {

    // MARK: - The bundle in a stored path

    /// The app bundle of a stored path: the path itself, or the bundle around the program
    /// that running apps are stored by. Nil for a program outside a bundle.
    static func bundlePath(ofStoredPath path: String) -> String? {
        // (First: an app may be inside another one, as Simulator.app is in Xcode.app.)
        if path.hasSuffix(".app") { return path }
        if let range = path.range(of: ".app/Contents/", options: .backwards) {
            return String(path[..<path.index(range.lowerBound, offsetBy: 4)])
        }
        return nil
    }

    /// The file name of that bundle ("Autodesk Fusion.app").
    static func bundleFileName(ofStoredPath path: String) -> String? {
        return bundlePath(ofStoredPath: path).map { ($0 as NSString).lastPathComponent }
    }

    // MARK: - The identifier

    /// Longer than any identifier; one like that can only come from a file made by hand.
    static let longestBundleID = 255

    /// `id` as an entry may hold it: nil for none, an empty one and one that is too long.
    static func readable(_ id: String?) -> String? {
        guard let id, !id.isEmpty, id.utf8.count <= longestBundleID else { return nil }
        return id
    }

    /// Small apps that only start the real one, which runs under another identifier (and
    /// from another folder): what is in the Applications folder, and so what is chosen in
    /// Finder, is never the app that runs. The launcher's identifier -> those the app it
    /// starts may run under. An entry stores the launcher's own; it is read through this
    /// table each time, so the table can grow without a change of what is stored.
    ///
    /// Only from sources that can be named. Autodesk Fusion: the launcher's identifier is
    /// in Homebrew's cask (homebrew-cask, `Casks/a/autodesk-fusion.rb`), and both, with
    /// the older name, in rxhanson/Multitouch-Community #84. The cask also quits
    /// "com.autodesk.fusion"; with the bundle's file name asked too, it can do no harm.
    static let launchers: [String: [String]] = [
        "com.autodesk.dls.streamer.scriptapp.Autodesk-Fusion": ["com.autodesk.fusion360", "com.autodesk.fusion"],
        "com.autodesk.dls.streamer.scriptapp.Autodesk-Fusion-360": ["com.autodesk.fusion360", "com.autodesk.fusion"],
    ]

    static func isLauncher(_ id: String?) -> Bool {
        return id.map { launchers[$0] != nil } ?? false
    }

    /// The identifiers under which the app of an entry that remembers `id` runs.
    static func runningIDs(of id: String) -> [String] {
        return launchers[id] ?? [id]
    }

    /// The identifier an entry stored under `path` remembers for an app that calls itself
    /// `id`. Nil for a program outside a bundle, which is known by its path alone.
    static func bundleIDToStore(_ id: String?, forStoredPath path: String) -> String? {
        return bundlePath(ofStoredPath: path) == nil ? nil : readable(id)
    }

    // MARK: - Remembering

    /// A running app, as far as an entry is found by it and learns from it.
    struct RunningApp {
        var bundlePath: String?
        var executablePath: String?
        var bundleID: String?

        init(bundlePath: String?, executablePath: String?, bundleID: String?) {
            self.bundlePath = bundlePath
            self.executablePath = executablePath
            self.bundleID = bundleID
        }

        /// What macOS's list of running apps holds; nothing on disk.
        init(_ application: NSRunningApplication) {
            self.init(
                bundlePath: application.bundleURL?.path,
                executablePath: application.executableURL?.path,
                bundleID: application.bundleIdentifier
            )
        }
    }

    /// Gives the entries of `running` their identifier: an entry found by its path (never
    /// one found by an identifier) that has none, or another one than the app at that path
    /// says. All of them are one change of the list, saved once; nothing happens when there
    /// is nothing new. Returns how many entries learned. Main thread.
    @discardableResult
    static func remember(_ running: [RunningApp], options: Options = .shared) -> Int {
        let list = options.application.applications
        guard list.count > 0 else { return 0 }
        var learned = 0
        for app in running {
            guard let entry = list.get(by: app.bundlePath) ?? list.get(by: app.executablePath),
                  let id = bundleIDToStore(app.bundleID, forStoredPath: entry.path),
                  entry.bundleID != id else { continue }
            entry.bundleID = id
            learned += 1
        }
        guard learned > 0 else { return 0 }
        // (An entry's identifier tells nobody by itself: the index first, then the readers.)
        list.update()
        options.markChanged(.application)
        AppSystemLog.note("Apps: learned the identifiers of \(learned) of the \(list.count) apps on the list")
        return learned
    }

    // MARK: - Entries from before

    /// The identifier in the Info.plist of the app at a path. A seam: none under XCTest,
    /// where a test says what there is.
    static var identifierOnDisk: (String) -> String? = { path in
        guard !AppRuntime.isRunningXCTest else { return nil }
        return ShortcutRingSuggestions.bundleIdentifier(ofApplicationAt: path)
    }

    /// Whether the app at a stored path may be looked at unasked: in the Applications
    /// folders and /System (`ScrollUtils.mayLookIntoBundle`), and in the user's Application
    /// Support, where apps that update themselves keep their versions. macOS asks nobody
    /// for these; a folder it guards (Documents, Downloads, another volume, and in
    /// Application Support the Contacts and what is the system's) is left alone. Pure.
    static func mayRead(_ path: String, homeDirectory: String = NSHomeDirectory()) -> Bool {
        guard StoredPathLinks.canBeAPath(path), !path.contains("/../") else { return false }
        if ScrollUtils.mayLookIntoBundle(atPath: path, homeDirectory: homeDirectory) { return true }
        let support = homeDirectory + "/Library/Application Support/"
        guard path.hasPrefix(support), let folder = path.dropFirst(support.count).split(separator: "/").first?.lowercased() else { return false }
        return folder != "addressbook" && !folder.hasPrefix("com.apple.")
    }

    /// Whether a stored path names its bundle's own app: the bundle, or a program right in
    /// its Contents/MacOS. Another program somewhere in the bundle has an entry for itself
    /// alone, and must not come to stand for the whole app.
    static func namesTheApp(_ path: String) -> Bool {
        guard let bundle = bundlePath(ofStoredPath: path) else { return false }
        let programs = bundle + "/Contents/MacOS/"
        return path == bundle || (path.hasPrefix(programs) && !path.dropFirst(programs.count).contains("/"))
    }

    /// Gives the entries that have no identifier the one of the app at their stored path,
    /// without waiting for it to run: an app that was updated before it ran once with this
    /// version of Scrollio is found all the same while its old folder is there. Read off
    /// the main thread, remembered on it. Nothing happens when every entry has one. A path
    /// with a symbolic link in it is not followed (it may lead to a guarded folder or a
    /// share): such an app teaches its entry when it runs.
    static func readMissing(options: Options = .shared, on queue: DispatchQueue = .global(qos: .utility), done: (() -> Void)? = nil) {
        let list = options.application.applications
        let missing = (0..<list.count).compactMap { list.get(by: $0) }.filter { $0.bundleID == nil }.map(\.path)
            .filter { namesTheApp($0) && mayRead($0) }
        guard !missing.isEmpty else { done?(); return }
        let read = identifierOnDisk
        queue.async {
            let found = missing.filter { !StoredPathLinks.holdsLink($0) }.compactMap { path in
                read(path).map { RunningApp(bundlePath: bundlePath(ofStoredPath: path), executablePath: path, bundleID: $0) }
            }
            DispatchQueue.main.async {
                if !found.isEmpty { remember(found, options: options) }
                done?()
            }
        }
    }
}

// MARK: - The one lookup

extension EnhanceArray where T == Application {

    /// The entry of a running app: by its bundle's path, by its program's, else by its
    /// identifier and its bundle's file name (see the head of this file). Asked for every
    /// wheel event: what comes later is read only when what came before found nothing, and
    /// the identifier only while an entry has one. Nothing on disk.
    func entry(
        bundlePath: String?, executablePath: @autoclosure () -> String?, bundleID: @autoclosure () -> String?
    ) -> Application? {
        return get(by: bundlePath) ?? get(by: executablePath()) ?? get(byBundleID: bundleID(), ofAppAt: bundlePath)
    }
}

// MARK: - Where an app is now

/// Where the app of an entry is now, for its name, its icon, its tooltip and "Show in
/// Finder". Looks on disk: for the settings and at quiet moments, never in an event.
enum ApplicationLocation {

    /// Whether there is something at a path. A seam for tests.
    static var fileExists: (String) -> Bool = { FileManager.default.fileExists(atPath: $0) }

    /// The apps macOS knows by an identifier, the one it prefers first. Under XCTest none:
    /// a test says which there are.
    static var copies: (String) -> [String] = { bundleID in
        guard !AppRuntime.isRunningXCTest else { return [] }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: bundleID).map(\.path)
    }

    /// The app of an entry is still where it was when it was added.
    static func isAtStoredPath(_ path: String) -> Bool {
        return fileExists(ApplicationIdentity.bundlePath(ofStoredPath: path) ?? path)
    }

    /// The stored path while the app is there; else the bundle of the same name and
    /// identifier that macOS knows (the app the entry's settings run in); else the stored
    /// path all the same.
    static func current(ofStoredPath path: String, bundleID: String?) -> String {
        guard let bundleID, let file = ApplicationIdentity.bundleFileName(ofStoredPath: path),
              !isAtStoredPath(path) else { return path }
        // (macOS may still name a copy that was just deleted.)
        for id in ApplicationIdentity.runningIDs(of: bundleID) {
            if let copy = copies(id).first(where: { ($0 as NSString).lastPathComponent == file && fileExists($0) }) {
                return copy
            }
        }
        return path
    }

    /// The same for the app the per-app list holds under `path`.
    static func current(ofStoredPath path: String) -> String {
        return current(ofStoredPath: path, bundleID: Options.shared.application.applications.get(by: path)?.bundleID)
    }
}

// MARK: - The watch

/// Remembers the identifiers of the apps on the list (`ApplicationIdentity.remember`): of
/// those that run when Scrollio starts, then of each app that starts or comes to the front;
/// and once of those the list has from before (`ApplicationIdentity.readMissing`).
/// Started once at launch (never under XCTest) and left on while Scrollio is paused: it
/// reads what macOS already tells and changes nothing in any event. Main thread.
final class ApplicationIdentityWatch {

    static let shared = ApplicationIdentityWatch()

    private var observers: [NSObjectProtocol] = []

    func start(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        running: [NSRunningApplication] = NSWorkspace.shared.runningApplications
    ) {
        guard observers.isEmpty else { return }
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { note in
                guard let application = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
                ApplicationIdentity.remember([ApplicationIdentity.RunningApp(application)])
            })
        }
        ApplicationIdentity.remember(running.map(ApplicationIdentity.RunningApp.init))
        ApplicationIdentity.readMissing()
    }

    func stop(center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        observers.forEach(center.removeObserver)
        observers = []
    }
}

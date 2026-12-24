//
//  ApplicationIdentityTests.swift
//  ScrollioTests
//
//  An app of the per-app list that an update put into another folder (Autodesk Fusion does
//  so with every update) keeps its settings: the entry also remembers the app's bundle
//  identifier. The rule (a path first, else the identifier and the bundle's file name), in
//  every reader at once; how an entry learns the identifier; how it is stored, exported and
//  imported; "+", "Choose in Finder…" and the menu bar's items adding no second entry; and
//  the name, the icon and "Show in Finder" following the app. Nothing on the Mac is looked
//  up but what a test makes in a temporary folder.
//

import XCTest
@testable import Scrollio_Debug

/// Autodesk Fusion as it is installed: a folder per version, and a launcher.
private enum Fusion {
    static let id = "com.autodesk.fusion360"
    static let launcherID = "com.autodesk.dls.streamer.scriptapp.Autodesk-Fusion"
    static let launcher = "/Users/someone/Applications/Autodesk Fusion.app"

    static func bundle(_ version: String) -> String {
        return "/Users/someone/Library/Application Support/Autodesk/webdeploy/production/\(version)/Autodesk Fusion.app"
    }
    static func program(_ version: String) -> String {
        return bundle(version) + "/Contents/MacOS/Autodesk Fusion"
    }
    static func inFront(_ version: String) -> ShortcutRingChoice.FrontApp {
        return .init(bundlePath: bundle(version), executablePath: program(version), bundleID: id)
    }
    static func inMenu(_ version: String) -> AppSmoothing.App {
        return .init(name: "Autodesk Fusion", bundlePath: bundle(version), executablePath: program(version), bundleID: id)
    }
    static func candidate(_ version: String) -> ApplicationCandidate {
        return .init(
            path: program(version), knownPaths: [bundle(version), program(version)], name: "Autodesk Fusion", icon: nil,
            bundleIdentifier: id
        )
    }
}

private func makeStore(_ applications: [Application]) -> EnhanceArray<Application> {
    return EnhanceArray<Application>(
        withArray: applications, matchKey: "path", forObserver: { Options.shared.markChanged(.application) }
    )
}

private func entry(_ path: String, _ bundleID: String? = nil) -> Application {
    let application = Application(path: path)
    application.bundleID = bundleID
    return application
}

/// An app bundle in a temporary folder of the test, with an Info.plist.
private func makeBundle(_ relativePath: String, in folder: URL, id: String, name: String) throws -> String {
    let bundle = folder.appendingPathComponent(relativePath)
    let programs = bundle.appendingPathComponent("Contents/MacOS")
    try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
    try Data().write(to: programs.appendingPathComponent(name))
    let info: NSDictionary = [
        "CFBundleIdentifier": id, "CFBundleName": name, "CFBundleExecutable": name, "CFBundlePackageType": "APPL",
    ]
    try info.write(to: bundle.appendingPathComponent("Contents/Info.plist"))
    return bundle.path
}

/// Saves and restores what the tests of this file change in the shared settings.
class ApplicationIdentityTestCase: XCTestCase {

    private var savedApplications: EnhanceArray<Application>!
    private var savedAllowlist = false
    private var savedScroll: OPTIONS_SCROLL_DEFAULT!
    private var savedBindings: [ButtonBinding] = []
    private var savedCopies: ((String) -> [String])!

    override func setUp() {
        super.setUp()
        savedApplications = Options.shared.application.applications
        savedAllowlist = Options.shared.application.allowlist
        savedScroll = Options.shared.scroll
        savedBindings = Options.shared.buttons.binding
        savedCopies = ApplicationLocation.copies
        Options.shared.application.applications = makeStore([])
        Options.shared.application.allowlist = false
        Options.shared.scroll = OPTIONS_SCROLL_DEFAULT()
    }

    override func tearDown() {
        ApplicationLocation.copies = savedCopies
        Options.shared.buttons.binding = savedBindings
        Options.shared.scroll = savedScroll
        Options.shared.application.allowlist = savedAllowlist
        Options.shared.application.applications = savedApplications
        ButtonUtils.shared.invalidateCache()
        savedCopies = nil
        savedScroll = nil
        savedApplications = nil
        super.tearDown()
    }

    func list(_ applications: Application...) {
        Options.shared.application.applications = makeStore(applications)
        ButtonUtils.shared.invalidateCache()
    }

    var stored: EnhanceArray<Application> {
        return Options.shared.application.applications
    }

    func storedPaths() -> [String] {
        return (0..<stored.count).compactMap { stored.get(by: $0)?.path }
    }

    /// An app bundle in `folder`. Showing its icon makes macOS write the app down in its
    /// list of apps; it is taken off again before the folder goes.
    func makeApp(_ relativePath: String, in folder: URL, id: String, name: String) throws -> String {
        let bundle = try makeBundle(relativePath, in: folder, id: id, name: name)
        addTeardownBlock {
            // (A test may have deleted the bundle: only one that is there can be taken off.)
            try? FileManager.default.createDirectory(atPath: bundle, withIntermediateDirectories: true)
            let tool = Process()
            tool.executableURL = URL(fileURLWithPath: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister")
            tool.arguments = ["-u", bundle]
            tool.standardOutput = FileHandle.nullDevice
            tool.standardError = FileHandle.nullDevice
            try? tool.run()
            tool.waitUntilExit()
        }
        return bundle
    }

    func temporaryFolder() throws -> URL {
        // By its real path (/var is a link itself).
        let resolved = try XCTUnwrap(realpath(FileManager.default.temporaryDirectory.path, nil))
        defer { free(resolved) }
        let folder = URL(fileURLWithPath: String(cString: resolved)).appendingPathComponent("scrollio-identity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder
    }
}

// MARK: - The rule

final class ApplicationIdentityTests: ApplicationIdentityTestCase {

    /// Regression (a user of Autodesk Fusion): every update is a new folder, so the entry,
    /// stored by its path alone, was not found any more and its settings seemed lost. Every
    /// reader finds it now, and the stored path stays the entry's name.
    func testAnAppInANewFolderIsFoundByEveryReader() throws {
        let trigger = RecordedEvent(type: .mouse, code: 3, modifiers: 0, deviceFilter: nil)
        func binding(_ action: String) -> ButtonBinding {
            return ButtonBinding(triggerEvent: trigger, systemShortcutName: action, isEnabled: true)
        }
        let savedFront = ButtonUtils.shared.frontApplication
        defer { ButtonUtils.shared.frontApplication = savedFront }
        ButtonUtils.shared.frontApplication = { Fusion.inFront("new") }
        let press = InputEvent(type: .mouse, code: 3, modifiers: [], phase: .down, source: .hidPP, device: nil)

        for path in [Fusion.program("old"), Fusion.bundle("old")] {
            for (id, isFound) in [(Fusion.id, true), (nil, false)] as [(String?, Bool)] {
                let fusion = entry(path, id)
                fusion.setOwnButtonBindings([binding("undo")])
                fusion.setUsesGeneralRing(false, general: .default)
                Options.shared.buttons.binding = [binding("copy")]
                list(fusion)
                let context = "\(path), identifier \(id ?? "none")"

                XCTAssertEqual(ApplicationButtons.entry(front: Fusion.inFront("new"), applications: stored) === fusion, isFound, context)
                XCTAssertEqual(ButtonUtils.shared.getBestMatchingBinding(for: press)?.systemShortcutName, isFound ? "undo" : "copy", context)
                let ring = ShortcutRingChoice.make(front: Fusion.inFront("new"), applications: stored, general: .default)
                XCTAssertEqual(ring.isAppsOwn, isFound, context)
                XCTAssertEqual(ring.appPath, isFound ? path : nil, context)
                XCTAssertEqual(AppSmoothing.entry(for: Fusion.inMenu("new"), in: stored) === fusion, isFound, context)
                XCTAssertEqual(PreferencesApplicationViewController.listedApplication(for: Fusion.candidate("new")) === fusion, isFound, context)
                XCTAssertEqual(fusion.path, path, "stored as it was")
            }
        }
    }

    /// The scroll engine's own lookup, with a real running app (the test host): its entry
    /// was made for a copy in another folder.
    func testTheScrollEngineFindsAMovedApp() throws {
        let host = NSRunningApplication.current
        let bundle = try XCTUnwrap(host.bundleURL?.path)
        let id = try XCTUnwrap(host.bundleIdentifier)
        let moved = "/elsewhere/" + (bundle as NSString).lastPathComponent

        list(entry(moved))
        XCTAssertNil(ScrollUtils.shared.getTargetApplication(from: host), "by the path alone it is lost")
        let known = entry(moved, id)
        list(known)
        XCTAssertTrue(ScrollUtils.shared.getTargetApplication(from: host) === known)
        XCTAssertTrue(AppSmoothing.entry(for: StatusItemManager.frontApp(host), in: stored) === known, "the menu bar the same")
        XCTAssertTrue(ApplicationButtons.entry(
            front: .init(bundlePath: bundle, bundleID: ShortcutRingChoice.FrontApp.current(host)?.bundleID), applications: stored
        ) === known)
        XCTAssertNil(ScrollUtils.shared.getTargetApplication(from: nil))
    }

    /// The identifier and the bundle's file name, both; a program outside a bundle and an
    /// app without an identifier only by the path.
    func testTheIdentifierCountsOnlyWithTheSameFileName() {
        let cases: [(name: String, stored: String, storedID: String?, running: String?, runningID: String?, found: Bool)] = [
            ("Fusion after an update", Fusion.program("a"), Fusion.id, Fusion.bundle("b"), Fusion.id, true),
            ("the same app moved", "/Users/x/Downloads/Foo.app", "foo", "/Applications/Foo.app", "foo", true),
            ("a new Unity editor", "/Applications/Unity/Hub/Editor/6000.1/Unity.app", "unity",
             "/Applications/Unity/Hub/Editor/6000.2/Unity.app", "unity", true),
            ("Xcode and its beta", "/Applications/Xcode.app", "com.apple.dt.Xcode", "/Applications/Xcode-beta.app", "com.apple.dt.Xcode", false),
            ("two Blenders by name", "/Applications/Blender 4.2.app", "blender", "/Applications/Blender 5.0.app", "blender", false),
            ("a name that only ends alike", "/Applications/Fusion.app", "x", "/Applications/Autodesk Fusion.app", "x", false),
            ("another app of that name", "/Applications/Notes.app", "com.apple.Notes", "/tmp/Notes.app", "com.example.notes", false),
            ("a running app without an identifier", "/Applications/Foo.app", "foo", "/opt/Foo.app", nil, false),
            ("two without one", "/Applications/Foo.app", nil, "/opt/Foo.app", nil, false),
            ("an entry that knows none", "/Applications/Foo.app", nil, "/opt/Foo.app", "foo", false),
            ("a program outside a bundle", "/usr/local/bin/tool", "tool", "/opt/bin/tool", "tool", false),
            ("no bundle in front", "/Applications/Foo.app", "foo", nil, "foo", false),
        ]
        for item in cases {
            let application = entry(item.stored, item.storedID)
            let found = makeStore([application]).entry(bundlePath: item.running, executablePath: nil, bundleID: item.runningID)
            XCTAssertEqual(found === application, item.found, item.name)
        }
    }

    /// A path always comes first, wherever its entry stands: two copies with an entry each
    /// keep their own settings. Of several entries known only by the identifier the last
    /// one counts, and of two entries of one path never the one no reader finds.
    func testAPathComesFirstAndOfSeveralTheLastCounts() {
        let old = entry(Fusion.bundle("1"), Fusion.id)
        let newer = entry(Fusion.program("2"), Fusion.id)
        for order in [[old, newer], [newer, old]] {
            let store = makeStore(order)
            func found(_ version: String) -> Application? {
                return store.entry(bundlePath: Fusion.bundle(version), executablePath: Fusion.program(version), bundleID: Fusion.id)
            }
            XCTAssertTrue(found("1") === old)
            XCTAssertTrue(found("2") === newer)
            XCTAssertTrue(found("3") === order.last, "neither path: the last")
        }

        let hidden = entry(Fusion.bundle("1"), Fusion.id)
        let counts = entry(Fusion.bundle("1"))
        let store = makeStore([hidden, counts])
        XCTAssertTrue(store.get(by: Fusion.bundle("1")) === counts)
        XCTAssertNil(store.entry(bundlePath: Fusion.bundle("2"), executablePath: nil, bundleID: Fusion.id),
                     "the entry no reader finds by its path is not found by its identifier either")
    }

    /// The index follows the list: an app that is removed, put back or replaced.
    func testTheIndexFollowsTheList() {
        let fusion = entry(Fusion.bundle("1"), Fusion.id)
        let store = makeStore([entry("/Applications/A.app", "a"), fusion])
        func found() -> Application? {
            return store.get(byBundleID: Fusion.id, ofAppAt: Fusion.bundle("2"))
        }
        XCTAssertTrue(found() === fusion)
        store.remove(at: 0)
        XCTAssertTrue(found() === fusion, "its place changed")
        store.remove(from: fusion.path)
        XCTAssertNil(found())
        store.insert(fusion, at: 0)
        XCTAssertTrue(found() === fusion)
    }

    /// Asked for every wheel event: the program's path and the identifier are read only when
    /// what came before found nothing, and the identifier only while an entry has one.
    func testNothingMoreIsReadThanIsNeeded() {
        var reads: [String] = []
        func look(in store: EnhanceArray<Application>, bundle: String) {
            reads = []
            _ = store.entry(
                bundlePath: bundle,
                executablePath: { reads.append("program"); return bundle + "/Contents/MacOS/x" }(),
                bundleID: { reads.append("identifier"); return "x" }()
            )
        }
        look(in: makeStore([entry("/Applications/A.app", "a")]), bundle: "/Applications/A.app")
        XCTAssertEqual(reads, [], "found by the bundle's path")
        look(in: makeStore([entry("/Applications/B.app/Contents/MacOS/x", "b")]), bundle: "/Applications/B.app")
        XCTAssertEqual(reads, ["program"])
        look(in: makeStore([entry("/Applications/A.app")]), bundle: "/Applications/C.app")
        XCTAssertEqual(reads, ["program"], "no entry has an identifier: as before")
        look(in: makeStore([entry("/Applications/A.app", "a")]), bundle: "/Applications/C.app")
        XCTAssertEqual(reads, ["program", "identifier"])
    }

    func testTheBundleInAStoredPathAndTheIdentifierToStore() {
        XCTAssertEqual(ApplicationIdentity.bundlePath(ofStoredPath: "/Applications/A.app"), "/Applications/A.app")
        XCTAssertEqual(ApplicationIdentity.bundlePath(ofStoredPath: "/Applications/A.app/Contents/MacOS/a"), "/Applications/A.app")
        XCTAssertEqual(ApplicationIdentity.bundlePath(ofStoredPath: "/A.app/Contents/Helpers/B.app/Contents/MacOS/b"),
                       "/A.app/Contents/Helpers/B.app", "the app itself, not the one around it")
        XCTAssertEqual(ApplicationIdentity.bundlePath(ofStoredPath: "/Xcode.app/Contents/Developer/Applications/Simulator.app"),
                       "/Xcode.app/Contents/Developer/Applications/Simulator.app", "stored by its bundle too")
        XCTAssertNil(ApplicationIdentity.bundlePath(ofStoredPath: "/usr/local/bin/tool"))

        let path = "/Applications/A.app"
        XCTAssertEqual(ApplicationIdentity.bundleIDToStore("a.b", forStoredPath: path), "a.b")
        XCTAssertNil(ApplicationIdentity.bundleIDToStore("a.b", forStoredPath: "/usr/local/bin/tool"))
        XCTAssertNil(ApplicationIdentity.bundleIDToStore("", forStoredPath: path))
        XCTAssertNil(ApplicationIdentity.bundleIDToStore(nil, forStoredPath: path))
        XCTAssertNil(ApplicationIdentity.bundleIDToStore(String(repeating: "a", count: 256), forStoredPath: path))
        // What is stored of Fusion's launcher is its own identifier; it is found as the app
        // it starts, under both of the launcher's names and nothing else.
        for launcher in [Fusion.launcherID, Fusion.launcherID + "-360"] {
            XCTAssertEqual(ApplicationIdentity.bundleIDToStore(launcher, forStoredPath: Fusion.launcher), launcher)
            XCTAssertTrue(ApplicationIdentity.isLauncher(launcher))
            let listed = entry(Fusion.launcher, launcher)
            let store = makeStore([listed])
            for id in [Fusion.id, "com.autodesk.fusion"] {
                XCTAssertTrue(store.entry(bundlePath: Fusion.bundle("1"), executablePath: nil, bundleID: id) === listed, id)
            }
            XCTAssertNil(store.entry(bundlePath: "/Applications/Other.app", executablePath: nil, bundleID: Fusion.id))
        }
        XCTAssertFalse(ApplicationIdentity.isLauncher(Fusion.id))
        XCTAssertFalse(ApplicationIdentity.isLauncher(nil))
        XCTAssertEqual(ApplicationIdentity.runningIDs(of: "a.b"), ["a.b"])
    }

    /// Regression (found by a simulated update): Fusion's entry and, after it, one for its
    /// launcher, which did nothing in 1.2.0. Both are found by Fusion's identifier, and the
    /// launcher's, as the last one, took over with the next update. The real app's entry
    /// comes first in either order; of two real ones still the last.
    func testTheRealAppsEntryComesBeforeItsLaunchers() {
        let real = entry(Fusion.program("1"), Fusion.id)
        let launcher = entry(Fusion.launcher, Fusion.launcherID)
        for order in [[real, launcher], [launcher, real]] {
            let store = makeStore(order)
            XCTAssertTrue(store.entry(bundlePath: Fusion.bundle("2"), executablePath: nil, bundleID: Fusion.id) === real)
            XCTAssertTrue(store.get(by: Fusion.launcher) === launcher)
        }
        let newer = entry(Fusion.program("2"), Fusion.id)
        XCTAssertTrue(makeStore([real, newer, launcher]).entry(bundlePath: Fusion.bundle("3"), executablePath: nil, bundleID: Fusion.id) === newer)
    }

    // MARK: - Learning the identifier

    /// Settings of the test's own, with `applications` on the list.
    private func makeOptions(_ applications: [Application]) -> (Options, UserDefaults) {
        let options = Options()
        options.defaults = TestDefaults.make(for: self)
        options.application.applications = EnhanceArray<Application>(withArray: applications, matchKey: "path")
        return (options, options.defaults)
    }

    private func running(_ version: String, id: String? = Fusion.id) -> ApplicationIdentity.RunningApp {
        return .init(bundlePath: Fusion.bundle(version), executablePath: Fusion.program(version), bundleID: id)
    }

    /// The whole way of a user of 1.2.0: an entry without an identifier learns it while
    /// Fusion runs from the stored folder, it is saved, and the next version is found.
    func testAnEntryFromBeforeLearnsItsIdentifierAndSurvivesTheNextUpdate() throws {
        let fusion = entry(Fusion.program("1"))
        fusion.scroll.speed = 2.5
        let (options, defaults) = makeOptions([entry("/Applications/A.app"), fusion])
        var changes = 0
        options.observe([.application]) { _ in
            changes += 1
            XCTAssertNotNil(options.application.applications.get(byBundleID: Fusion.id, ofAppAt: Fusion.bundle("9")),
                            "the readers that are told find it already")
        }

        XCTAssertEqual(ApplicationIdentity.remember([running("1")], options: options), 1)
        XCTAssertEqual(fusion.bundleID, Fusion.id)
        XCTAssertEqual(changes, 1)
        XCTAssertEqual(ApplicationIdentity.remember([running("1")], options: options), 0, "once")
        XCTAssertEqual(changes, 1)

        options.flushPendingSaves()
        let data = try XCTUnwrap(defaults.data(forKey: "applications"))
        let again = try EnhanceArray<Application>(withData: data, matchKey: "path")
        let found = try XCTUnwrap(again.entry(bundlePath: Fusion.bundle("2"), executablePath: Fusion.program("2"), bundleID: Fusion.id))
        XCTAssertEqual(found.path, Fusion.program("1"))
        XCTAssertEqual(found.scroll.speed, 2.5)
        XCTAssertNil(again.get(by: "/Applications/A.app")?.bundleID)
    }

    /// Only the app at the stored path teaches the entry: never one found by an identifier,
    /// one without an identifier or a program outside a bundle. A wrong identifier (from a
    /// settings file) is put right, and several entries are one change.
    func testOnlyTheAppAtTheStoredPathTeachesTheEntry() {
        let fusion = entry(Fusion.bundle("1"))
        let tool = entry("/usr/local/bin/tool")
        let wrong = entry("/Applications/Notes.app", "com.apple.Safari")
        let (options, _) = makeOptions([fusion, tool, wrong])
        var changes = 0
        options.observe([.application]) { _ in changes += 1 }

        XCTAssertEqual(ApplicationIdentity.remember([
            running("2"), running("1", id: nil), running("1", id: ""),
            .init(bundlePath: "/usr/local/bin/tool", executablePath: "/usr/local/bin/tool", bundleID: "tool"),
            .init(bundlePath: nil, executablePath: nil, bundleID: "nothing"),
        ], options: options), 0)
        XCTAssertNil(fusion.bundleID)
        XCTAssertNil(tool.bundleID)
        XCTAssertEqual(changes, 0)

        XCTAssertEqual(ApplicationIdentity.remember([
            running("1"), .init(bundlePath: "/Applications/Notes.app", executablePath: nil, bundleID: "com.apple.Notes"),
        ], options: options), 2)
        XCTAssertEqual(fusion.bundleID, Fusion.id)
        XCTAssertEqual(wrong.bundleID, "com.apple.Notes")
        XCTAssertEqual(changes, 1, "one change for all of them")

        // Fusion's launcher, seen running, teaches its entry its own identifier.
        let launcher = entry(Fusion.launcher)
        let (others, _) = makeOptions([launcher])
        ApplicationIdentity.remember([.init(bundlePath: Fusion.launcher, executablePath: nil, bundleID: Fusion.launcherID)], options: others)
        XCTAssertEqual(launcher.bundleID, Fusion.launcherID)
    }

    /// Regression: an entry from before learned its identifier only once the app ran from
    /// the stored folder, so an update of the app that came first lost the settings all the
    /// same. It is read from the app at the stored path, off the main thread, while that is
    /// there: only for entries that have none, only where macOS asks nobody, one change.
    func testAnEntryFromBeforeLearnsItsIdentifierFromTheAppAtItsPath() {
        let saved = ApplicationIdentity.identifierOnDisk
        defer { ApplicationIdentity.identifierOnDisk = saved }
        let support = NSHomeDirectory() + "/Library/Application Support/Autodesk/webdeploy/production/"
        let fusion = entry(support + "1/Autodesk Fusion.app/Contents/MacOS/Autodesk Fusion")
        let known = entry("/Applications/Known.app", "known")
        let gone = entry("/Applications/Gone.app")
        let guarded = entry(NSHomeDirectory() + "/Documents/Private.app")
        let elsewhere = entry("/Volumes/Share/Shared.app")
        let climbing = entry(support + "../../../Documents/Climbing.app")
        let tool = entry("/Applications/tool")
        let helper = entry("/Applications/Suite.app/Contents/SharedSupport/bin/helper")
        let (options, _) = makeOptions([fusion, known, gone, guarded, elsewhere, climbing, tool, helper])
        var changes = 0
        options.observe([.application]) { _ in changes += 1 }
        var asked: [String] = []
        ApplicationIdentity.identifierOnDisk = { path in
            XCTAssertFalse(Thread.isMainThread)
            asked.append(path)
            return path == fusion.path ? Fusion.id : nil
        }

        func read() {
            let done = expectation(description: "read")
            ApplicationIdentity.readMissing(options: options) { done.fulfill() }
            wait(for: [done], timeout: 10)
        }
        read()
        XCTAssertEqual(asked, [fusion.path, gone.path])
        XCTAssertEqual(fusion.bundleID, Fusion.id)
        XCTAssertEqual(changes, 1)
        XCTAssertTrue(options.application.applications.entry(
            bundlePath: support + "2/Autodesk Fusion.app", executablePath: nil, bundleID: Fusion.id
        ) === fusion, "updated before it ran once")
        XCTAssertTrue([gone, guarded, elsewhere, climbing, tool, helper].allSatisfy { $0.bundleID == nil })
        XCTAssertEqual(known.bundleID, "known")

        read()
        XCTAssertEqual(changes, 1, "nothing new: no change, no save")
    }

    /// What may be read unasked: never a folder macOS would ask the user about, not through
    /// a link either, and never for a second program inside a bundle, whose entry is for
    /// that program alone.
    func testAnAppIsReadUnaskedOnlyWhereNobodyIsAsked() throws {
        let home = "/Users/x"
        let support = home + "/Library/Application Support/"
        let cases: [(String, Bool)] = [
            ("/Applications/A.app", true), (home + "/Applications/A.app", true), ("/System/Applications/A.app", true),
            (support + "Autodesk/webdeploy/production/1/Autodesk Fusion.app", true),
            (support + "JetBrains/Toolbox/apps/IDEA/IntelliJ IDEA.app", true),
            (home + "/Documents/A.app", false), (home + "/Downloads/A.app", false), (home + "/Library/Containers/a/A.app", false),
            (support + "AddressBook/A.app", false), (support + "com.apple.TCC/A.app", false),
            (support + "../../Documents/A.app", false), ("/Users/y/Library/Application Support/A/A.app", false),
            ("/Volumes/Disk/A.app", false), ("/System/Volumes/Data/Users/x/Documents/A.app", false), ("A.app", false),
            (support + "A/" + String(repeating: "a", count: 1024) + ".app", false),
        ]
        for (path, may) in cases {
            XCTAssertEqual(ApplicationIdentity.mayRead(path, homeDirectory: home), may, path)
        }

        let suite = "/Applications/Suite.app"
        XCTAssertTrue(ApplicationIdentity.namesTheApp(suite))
        XCTAssertTrue(ApplicationIdentity.namesTheApp(suite + "/Contents/MacOS/Suite"))
        for path in ["/Contents/SharedSupport/bin/helper", "/Contents/MacOS/bin/helper", "/Suite"] {
            XCTAssertFalse(ApplicationIdentity.namesTheApp(suite + path), path)
        }
        XCTAssertFalse(ApplicationIdentity.namesTheApp("/usr/local/bin/tool"))

        let folder = try temporaryFolder()
        let real = folder.appendingPathComponent("real/A.app")
        try FileManager.default.createDirectory(at: real, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appendingPathComponent("link"), withDestinationURL: folder.appendingPathComponent("real"))
        XCTAssertFalse(StoredPathLinks.holdsLink(real.path))
        XCTAssertFalse(StoredPathLinks.holdsLink(folder.path + "/none/A.app"))
        XCTAssertTrue(StoredPathLinks.holdsLink(folder.path + "/link/A.app"))
    }

    /// The watch: the apps that run when it starts, then each that comes to the front.
    func testTheWatchTeachesAtTheStartAndWhenAnAppComesToTheFront() throws {
        let host = NSRunningApplication.current
        let path = try XCTUnwrap(host.bundleURL?.path)
        let center = NotificationCenter()
        let watch = ApplicationIdentityWatch()
        defer { watch.stop(center: center) }

        let atStart = entry(path)
        list(atStart)
        watch.start(center: center, running: [host])
        XCTAssertEqual(atStart.bundleID, host.bundleIdentifier)

        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification] {
            let later = entry(path)
            list(later)
            center.post(name: name, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: host])
            XCTAssertEqual(later.bundleID, host.bundleIdentifier, name.rawValue)
        }

        watch.stop(center: center)
        let after = entry(path)
        list(after)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: host])
        XCTAssertNil(after.bundleID)
    }
}

// MARK: - What is stored, and the settings file

final class ApplicationIdentityStorageTests: ApplicationIdentityTestCase {

    private func object(_ application: Application) throws -> NSDictionary {
        return try XCTUnwrap(JSONSerialization.jsonObject(with: try JSONEncoder().encode(application)) as? NSDictionary)
    }

    /// Canary: one optional key, "bundleID", frozen. An entry from before reads and writes
    /// back unchanged; a value that cannot be an identifier is none and the entry stays.
    func testTheIdentifierIsOneOptionalKeyWithAFrozenName() throws {
        XCTAssertEqual(Set(try object(entry("/Applications/A.app")).allKeys as? [String] ?? []), ["path", "displayName", "inherit", "scroll"])
        XCTAssertEqual(try object(entry("/Applications/A.app", "a.b"))["bundleID"] as? String, "a.b")

        let old = StoredDataCanaryTests.readableApp
        func read(_ json: String) throws -> Application {
            return try JSONDecoder().decode(Application.self, from: Data(json.utf8))
        }
        let before = try JSONSerialization.jsonObject(with: Data(old.utf8)) as? NSDictionary
        XCTAssertEqual(try object(read(old)), before, "as it was")

        func with(_ value: String) -> String {
            return "{\"bundleID\":\(value)," + old.dropFirst()
        }
        let known = try read(with(#""com.example.A""#))
        XCTAssertEqual(known.bundleID, "com.example.A")
        XCTAssertEqual(try object(known), try JSONSerialization.jsonObject(with: Data(with(#""com.example.A""#).utf8)) as? NSDictionary)
        for strange in ["7", "null", "\"\"", "[\"a\"]", "{}", "\"" + String(repeating: "a", count: 256) + "\""] {
            let application = try read(with(strange))
            XCTAssertNil(application.bundleID, strange)
            XCTAssertEqual(try object(application), before, "the entry stays: \(strange)")
        }
    }

    /// A settings file carries the identifier, so Fusion's settings also work on another
    /// Mac, where neither the account nor the version's folder is the same. A file from
    /// before reads as it did.
    func testASettingsFileCarriesTheIdentifier() throws {
        let options = Options()
        options.defaults = TestDefaults.make(for: self)
        options.application.applications = EnhanceArray<Application>(
            withArray: [entry(Fusion.program("1"), Fusion.id), entry("/Applications/A.app")], matchKey: "path"
        )
        let file = try SettingsFile.export(from: options, bundleInfo: [:]).get()
        let contents = try SettingsFile.read(file).get()
        XCTAssertEqual(contents.applications?.map(\.bundleID), [Fusion.id, nil])
        XCTAssertEqual(contents.unreadableEntries, 0)

        let values = try XCTUnwrap(SettingsFile.storeValues(of: contents, managedByScrollio: false))
        let data = try XCTUnwrap(values["applications"] as? Data)
        let imported = try EnhanceArray<Application>(withData: data, matchKey: "path")
        let elsewhere = "/Users/other/Library/Application Support/Autodesk/webdeploy/production/7/Autodesk Fusion.app"
        XCTAssertEqual(imported.entry(bundlePath: elsewhere, executablePath: nil, bundleID: Fusion.id)?.path, Fusion.program("1"))
    }

    /// The sheet names the app the entry's settings run in: the bundle's name, which the
    /// identifier counts only together with. Before, it named the program inside, so a file
    /// could say "Notes" for buttons that run in Safari.
    func testTheSheetNamesTheAppTheIdentifierCountsFor() {
        let disguised = entry("/tmp/Safari.app/Contents/MacOS/Notes", "com.apple.Safari")
        XCTAssertNotNil(makeStore([disguised]).entry(bundlePath: "/Applications/Safari.app", executablePath: nil, bundleID: "com.apple.Safari"))
        XCTAssertEqual(SettingsFileText.name(of: disguised), "Safari")
        let other = entry("/tmp/Notes.app", "com.apple.Safari")
        XCTAssertNil(makeStore([other]).entry(bundlePath: "/Applications/Safari.app", executablePath: nil, bundleID: "com.apple.Safari"))
        XCTAssertEqual(SettingsFileText.name(of: other), "Notes")
        XCTAssertEqual(SettingsFileText.name(of: entry("/usr/local/bin/tool")), "tool")
        // An app inside another one is named itself, as its settings run in it.
        let simulator = "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app"
        XCTAssertEqual(SettingsFileText.name(of: entry(simulator)), "Simulator")
        XCTAssertEqual(SettingsFileText.name(of: entry(simulator + "/Contents/MacOS/Simulator")), "Simulator")
    }

    /// An import of a file from before keeps the identifier an app of the list is known by,
    /// under the very same path only; the file's own comes first.
    func testAnImportOfAnOlderFileKeepsWhatTheListKnows() throws {
        func options(_ applications: [Application]) -> Options {
            let options = Options()
            options.defaults = TestDefaults.make(for: self)
            options.readOptions()
            options.application.applications = EnhanceArray<Application>(withArray: applications, matchKey: "path")
            return options
        }
        let file = try SettingsFile.export(from: options([
            entry(Fusion.program("1")), entry("/Applications/A.app", "of.the.file"), entry("/Applications/B.app"),
        ]), bundleInfo: [:]).get()
        let mine = options([entry(Fusion.program("1"), Fusion.id), entry("/Applications/A.app", "of.the.list"), entry("/Other/B.app", "b")])
        XCTAssertTrue(SettingsFile.apply(try SettingsFile.read(file).get(), to: mine))
        let list = mine.application.applications
        XCTAssertEqual((0..<list.count).map { list.get(by: $0)?.bundleID }, [Fusion.id, "of.the.file", nil])
        XCTAssertNotNil(list.entry(bundlePath: Fusion.bundle("2"), executablePath: nil, bundleID: Fusion.id))
    }

    /// Two files that differ only in what Scrollio learned by itself hold the same settings:
    /// they do not take two of the few places for copies. Anything else still counts.
    func testALearnedIdentifierMakesNoOtherSettings() throws {
        func file(_ application: Application) throws -> Data {
            let options = Options()
            options.defaults = TestDefaults.make(for: self)
            options.application.applications = EnhanceArray<Application>(withArray: [application], matchKey: "path")
            return try SettingsFile.export(from: options, bundleInfo: [:]).get()
        }
        let one = try file(entry("/Applications/A.app"))
        XCTAssertTrue(SettingsFile.holdSameSettings(one, try file(entry("/Applications/A.app", "a"))))
        XCTAssertFalse(SettingsFile.holdSameSettings(one, try file(entry("/Applications/B.app", "a"))))
        let own = entry("/Applications/A.app", "a")
        own.inherit.toggle()
        XCTAssertFalse(SettingsFile.holdSameSettings(one, try file(own)))
    }
}

// MARK: - Apps and the menu bar

final class ApplicationIdentityAppsPaneTests: ApplicationIdentityTestCase {

    private func makeController(running: [ApplicationCandidate] = []) -> PreferencesApplicationViewController {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesSplitViewController.self))
        let controller = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.application) as! PreferencesApplicationViewController
        controller.uiStateDefaults = TestDefaults.make(for: self)
        controller.runningApplications = { running }
        controller.presentMenu = { _, _ in }
        controller.chooseApplications = { _, _ in XCTFail("no open panel was expected") }
        _ = controller.view
        return controller
    }

    /// "+" shows an updated Fusion ticked, and nothing adds it a second time: not "+", not
    /// "Settings for …", not "Smooth Scrolling in …" (which added one at the click).
    func testAnUpdatedAppIsNotAddedASecondTime() throws {
        let fusion = entry(Fusion.program("1"), Fusion.id)
        list(fusion)
        let controller = makeController(running: [Fusion.candidate("2")])
        let item = try XCTUnwrap(controller.makeAddMenu().items.first)
        XCTAssertFalse(item.isEnabled)
        XCTAssertEqual(item.state, .on)
        controller.addRunningApplication(item)
        XCTAssertEqual(storedPaths(), [fusion.path])

        controller.showSettings(for: Fusion.inMenu("2"))
        XCTAssertTrue(controller.detailController?.application === fusion, "its page, not the line that offers to add it")
        XCTAssertEqual(storedPaths(), [fusion.path])

        XCTAssertEqual(AppSmoothing.toggle(Fusion.inMenu("2"), list: Options.shared.application, scrolling: Options.shared.scroll),
                       .ownSettingsWithSmoothingOff)
        XCTAssertEqual(storedPaths(), [fusion.path])
        XCTAssertFalse(fusion.scroll.smooth)
    }

    /// Every way of adding an app gives the new entry its identifier.
    func testANewEntryKnowsItsIdentifier() throws {
        let controller = makeController(running: [Fusion.candidate("1")])
        controller.addRunningApplication(try XCTUnwrap(controller.makeAddMenu().items.first))
        XCTAssertEqual(stored.get(by: Fusion.program("1"))?.bundleID, Fusion.id)

        list()
        XCTAssertEqual(AppSmoothing.toggle(Fusion.inMenu("1"), list: Options.shared.application, scrolling: Options.shared.scroll),
                       .addWithSmoothingOff)
        XCTAssertEqual(stored.get(by: 0)?.bundleID, Fusion.id)

        list()
        controller.showSettings(for: Fusion.inMenu("1"))
        controller.addOfferedApplication(nil)
        XCTAssertEqual(stored.get(by: 0)?.bundleID, Fusion.id)

        list()
        let bundle = try makeApp("Foo.app", in: try temporaryFolder(), id: "com.example.foo", name: "Foo")
        controller.addApplications(at: [URL(fileURLWithPath: bundle)])
        XCTAssertEqual(stored.get(by: bundle)?.bundleID, "com.example.foo")
    }

    /// What Finder shows of Fusion is its launcher, which never is the app in front: chosen
    /// there, the settings run in Fusion itself, and with Fusion on the list already there
    /// is no second entry.
    func testFusionsLauncherChosenInFinderStandsForFusion() throws {
        let folder = try temporaryFolder()
        let launcher = try makeApp("Applications/Autodesk Fusion.app", in: folder, id: Fusion.launcherID, name: "Autodesk Fusion")
        let controller = makeController()
        controller.addApplications(at: [URL(fileURLWithPath: launcher)])
        let added = try XCTUnwrap(stored.get(by: launcher))
        XCTAssertEqual(added.bundleID, Fusion.launcherID)
        XCTAssertTrue(ApplicationButtons.entry(front: Fusion.inFront("1"), applications: stored) === added)
        // The real app chosen afterwards is the one on the list too.
        let chosen = try makeApp("webdeploy/0/Autodesk Fusion.app", in: folder, id: Fusion.id, name: "Autodesk Fusion")
        controller.addApplications(at: [URL(fileURLWithPath: chosen)])
        XCTAssertEqual(storedPaths(), [launcher])

        // On the list already, and really there (an old version that stays on disk).
        let real = entry(try makeApp("webdeploy/1/Autodesk Fusion.app", in: folder, id: Fusion.id, name: "Autodesk Fusion"), Fusion.id)
        list(real)
        controller.addApplications(at: [URL(fileURLWithPath: launcher)])
        XCTAssertEqual(storedPaths(), [real.path])

        // The launcher was on the list before entries knew identifiers: chosen again, it learns.
        let old = entry(launcher)
        list(old)
        controller.addApplications(at: [URL(fileURLWithPath: launcher)])
        XCTAssertEqual(storedPaths(), [launcher])
        XCTAssertEqual(old.bundleID, Fusion.launcherID)
    }

    /// "Choose in Finder…" for a copy of an app that is on the list: a second copy gets an
    /// entry (and settings) of its own; an app that only moved is the one on the list.
    func testASecondCopyChosenInFinderGetsItsOwnEntryAndAMovedAppDoesNot() throws {
        let folder = try temporaryFolder()
        let first = try makeApp("One/Foo.app", in: folder, id: "com.example.foo", name: "Foo")
        let second = try makeApp("Two/Foo.app", in: folder, id: "com.example.foo", name: "Foo")
        let controller = makeController()
        let foo = entry(first, "com.example.foo")
        list(foo)
        controller.addApplications(at: [URL(fileURLWithPath: second)])
        XCTAssertEqual(storedPaths(), [first, second])

        try FileManager.default.removeItem(atPath: first)
        list(foo)
        controller.addApplications(at: [URL(fileURLWithPath: second)])
        XCTAssertEqual(storedPaths(), [first], "nothing is left at the stored path: the app was moved")
    }

    /// Undo of "Remove App" goes by the path alone: with a second copy on the list, the
    /// removed one comes back as itself and its settings never go onto the other.
    func testUndoOfARemovalNeverGoesOntoAnotherCopy() throws {
        let first = entry("/One/Foo.app", "com.example.foo")
        first.inherit = false
        let second = entry("/Two/Foo.app", "com.example.foo")
        list(first, second)
        let controller = makeController()
        let undo = try makeUndo(for: controller)
        remove(first, in: controller, undo)
        XCTAssertEqual(storedPaths(), [second.path])
        undo.undo()
        XCTAssertEqual(storedPaths(), [first.path, second.path])
        XCTAssertTrue(stored.get(by: first.path) === first)
        XCTAssertTrue(second.inherit)
        undo.redo()
        undo.undo()
        XCTAssertEqual(storedPaths(), [first.path, second.path])
        XCTAssertTrue(second.inherit)
    }

    /// Regression: an updated Fusion removed, added again (under its new path), then Undo:
    /// there were two entries, and the one that came back did nothing.
    func testUndoOfARemovalFindsAnAppAddedAgainFromItsNewFolder() throws {
        let fusion = entry(Fusion.program("1"), Fusion.id)
        fusion.inherit = false
        fusion.scroll.speed = 2.5
        list(fusion)
        let controller = makeController(running: [Fusion.candidate("2")])
        let undo = try makeUndo(for: controller)
        remove(fusion, in: controller, undo)
        controller.addRunningApplication(try XCTUnwrap(controller.makeAddMenu().items.first))
        controller.showList(focusList: false)
        XCTAssertEqual(storedPaths(), [Fusion.program("2")])

        undo.undo()
        XCTAssertEqual(storedPaths(), [Fusion.program("2")], "one entry for the app")
        let found = try XCTUnwrap(ApplicationButtons.entry(front: Fusion.inFront("2"), applications: stored))
        XCTAssertFalse(found.inherit)
        XCTAssertEqual(found.scroll.speed, 2.5, "with the removed settings")
        undo.redo()
        XCTAssertTrue(found.inherit)
    }

    private func makeUndo(for controller: NSViewController) throws -> UndoManager {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: PreferencesWindowLayout.contentWidth, height: 600),
            styleMask: [.titled], backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentViewController = controller
        addTeardownBlock { window.close() }
        let undo = try XCTUnwrap(window.undoManager)
        undo.groupsByEvent = false
        return undo
    }

    private func remove(_ application: Application, in controller: PreferencesApplicationViewController, _ undo: UndoManager) {
        undo.beginUndoGrouping()
        controller.removeApplication(withID: application.path)
        undo.endUndoGrouping()
    }

    // MARK: - Where the app is now

    /// The name, the icon's place, the tooltip, "Show in Finder" and the ring's mark follow
    /// the app to where macOS knows it once nothing is left at the stored path: the bundle
    /// of the same name only. While the stored one is there, nothing is asked.
    func testNameAndPlaceFollowTheApp() throws {
        let folder = try temporaryFolder()
        let old = try makeApp("1/Studio.app", in: folder, id: "com.example.studio", name: "Studio One")
        let new = try makeApp("2/Studio.app", in: folder, id: "com.example.studio", name: "Studio Two")
        let beta = try makeApp("Studio Beta.app", in: folder, id: "com.example.studio", name: "Studio Beta")
        var asked: [String] = []
        ApplicationLocation.copies = { asked.append($0); return [beta, new] }

        let studio = entry(old + "/Contents/MacOS/Studio One", "com.example.studio")
        list(studio)
        XCTAssertEqual(studio.currentPath, studio.path)
        XCTAssertEqual(studio.getName(), "Studio One")
        let mark = ShortcutRingAppMark.make(forPath: studio.path)
        XCTAssertEqual(mark.name, "Studio One")
        XCTAssertEqual(asked, [])

        try FileManager.default.removeItem(atPath: old)
        XCTAssertEqual(studio.currentPath, new)
        XCTAssertEqual(asked, ["com.example.studio"])
        XCTAssertEqual(studio.getName(), "Studio Two")
        XCTAssertTrue(try XCTUnwrap(mark.file).isOutdated, "the ring makes its mark again")
        let renewed = ShortcutRingAppMark.make(forPath: studio.path)
        XCTAssertEqual(renewed.name, "Studio Two")
        XCTAssertFalse(try XCTUnwrap(renewed.file).isOutdated)

        let detail = ApplicationDetailViewController(application: studio, uiStateDefaults: TestDefaults.make(for: self), part: nil)
        var revealed: [String] = []
        detail.revealInFinder = { revealed.append($0.path) }
        _ = detail.view
        detail.showInFinderClick(NSButton())
        XCTAssertEqual(revealed, [new])
        XCTAssertEqual(detail.headerRow.toolTip?.hasSuffix("2/Studio.app"), true, detail.headerRow.toolTip ?? "none")

        // The update goes on: where the mark was made from counts too.
        try FileManager.default.removeItem(atPath: new)
        XCTAssertTrue(try XCTUnwrap(renewed.file).isOutdated)
        // A copy macOS still names although it was deleted is none.
        XCTAssertEqual(studio.currentPath, studio.path)
        // Known under another name only, or not at all: the stored path, as before.
        ApplicationLocation.copies = { _ in [beta] }
        XCTAssertEqual(studio.currentPath, studio.path)
        ApplicationLocation.copies = { _ in [] }
        XCTAssertEqual(studio.currentPath, studio.path)
        // An entry that knows no identifier asks nothing.
        ApplicationLocation.copies = { _ in XCTFail("asked"); return [] }
        XCTAssertEqual(entry(old).currentPath, old)
    }

    /// The suggested ring of an app is found by the identifier the entry remembers, also
    /// when nothing is left at its path.
    func testTheSuggestedRingIsFoundByTheRememberedIdentifier() throws {
        let saved = ShortcutRingSuggestions.bundleIdentifierOfApplication
        defer { ShortcutRingSuggestions.bundleIdentifierOfApplication = saved }
        ShortcutRingSuggestions.bundleIdentifierOfApplication = { _ in nil }
        XCTAssertEqual(ShortcutRingSuggestions.suggestion(for: entry(Fusion.program("1"), Fusion.id))?.appName, "Autodesk Fusion")
        XCTAssertEqual(ShortcutRingSuggestions.suggestion(for: entry(Fusion.launcher, Fusion.launcherID))?.appName, "Autodesk Fusion")
        XCTAssertNil(ShortcutRingSuggestions.suggestion(for: entry(Fusion.program("1"))))
    }
}

// MARK: - That it is connected

/// The places where the rule meets the app. Each of these lines could be taken out, or go
/// by the path alone, without a test of the rule itself noticing.
final class ApplicationIdentityConnectionTests: ApplicationIdentityTestCase {

    private func makeController(running: [ApplicationCandidate] = []) -> PreferencesApplicationViewController {
        let storyboard = NSStoryboard(name: "Main", bundle: Bundle(for: PreferencesSplitViewController.self))
        let controller = storyboard.instantiateController(withIdentifier: PANEL_IDENTIFIER.application) as! PreferencesApplicationViewController
        controller.uiStateDefaults = TestDefaults.make(for: self)
        controller.runningApplications = { running }
        controller.presentMenu = { _, _ in }
        controller.chooseApplications = { _, _ in XCTFail("no open panel was expected") }
        _ = controller.view
        return controller
    }

    /// The launch code starts the watch: without that line no entry from before ever learns
    /// its identifier. The launch code does not run under XCTest: read from the source.
    func testTheWatchIsStartedAtLaunch() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let source = try String(contentsOf: root.appendingPathComponent("Scrollio/AppDelegate.swift"), encoding: .utf8)
        let code = source.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.hasPrefix("//") }
        let launch = try XCTUnwrap(code.firstIndex { $0.hasPrefix("func applicationDidFinishLaunching(") })
        let next = code[(launch + 1)...].firstIndex { $0.contains("func ") } ?? code.endIndex
        let start = try XCTUnwrap(
            code[launch..<next].firstIndex(of: "ApplicationIdentityWatch.shared.start()"), "no entry would learn its identifier"
        )
        XCTAssertTrue(code[launch..<start].contains("guard AppRuntime.shouldRunAppStartupSideEffects else { return }"),
                      "and never under XCTest")
    }

    /// "+" stores a running app by its program's path: the watch teaches such an entry too,
    /// at the start and when the app comes to the front.
    func testTheWatchTeachesAnEntryStoredByItsProgram() throws {
        let host = NSRunningApplication.current
        let program = try XCTUnwrap(host.executableURL?.path)
        let center = NotificationCenter()
        let watch = ApplicationIdentityWatch()
        defer { watch.stop(center: center) }

        let atStart = entry(program)
        list(atStart)
        watch.start(center: center, running: [host])
        XCTAssertEqual(atStart.bundleID, host.bundleIdentifier)

        let later = entry(program)
        list(later)
        center.post(name: NSWorkspace.didActivateApplicationNotification, object: nil, userInfo: [NSWorkspace.applicationUserInfoKey: host])
        XCTAssertEqual(later.bundleID, host.bundleIdentifier)
    }

    /// The gestures and the thumb wheel are the app's own in the new folder too, as its
    /// buttons and its ring are.
    func testTheGesturesAndTheThumbWheelFollowTheApp() {
        for (id, isFound) in [(Fusion.id, true), (nil, false)] as [(String?, Bool)] {
            let fusion = entry(Fusion.program("old"), id)
            fusion.setUsesGeneralGestures(false, general: .default)
            fusion.setOwnThumbWheelFunction(.zoom)
            list(fusion)
            let context = "identifier \(id ?? "none")"
            let gestures = MouseGestureChoice.make(front: Fusion.inFront("new"), applications: stored, general: .default)
            XCTAssertEqual(gestures.isAppsOwn, isFound, context)
            let wheel = ThumbWheelChoice.own(front: { Fusion.inFront("new") }, applications: stored)
            XCTAssertEqual(wheel?.function, isFound ? .zoom : nil, context)
        }
    }

    /// The icon follows the app like its name: on the list and its page, on the chip over the
    /// drawing of the mouse, and in the middle of its ring. And the row's tooltip.
    func testTheIconsAndTheRowsTooltipFollowTheApp() throws {
        let calculator = "/System/Applications/Calculator.app"
        try XCTSkipUnless(FileManager.default.fileExists(atPath: calculator))
        ApplicationLocation.copies = { $0 == "com.apple.calculator" ? [calculator] : [] }
        let moved = entry("/gone/1/Calculator.app/Contents/MacOS/Calculator", "com.apple.calculator")
        list(moved)
        func pixels(_ image: NSImage?) throws -> Data {
            return try XCTUnwrap(ShortcutRingFace.drawnIcon(try XCTUnwrap(image), side: ShortcutRingArtwork.appIconSide).tiffRepresentation)
        }
        let right = try pixels(Utils.getApplicationIcon(fromPath: calculator))
        XCTAssertNotEqual(try pixels(Utils.getApplicationIcon(fromPath: moved.path)), right, "the icon of nothing is another one")

        XCTAssertEqual(try pixels(moved.getIcon()), right, "the list and the page")
        let chip = TriggerAppChip()
        chip.path = moved.path
        XCTAssertEqual(try pixels(chip.image), right, "the drawing of the mouse")
        XCTAssertEqual(ShortcutRingAppMark.make(forPath: moved.path).icon.tiffRepresentation, right, "the ring")

        let row = try XCTUnwrap(makeController().list.rows.first)
        XCTAssertEqual(row.toolTip?.hasSuffix("\n" + calculator), true, row.toolTip ?? "none")
    }

    /// What "+" offers carries the identifier macOS lists the app with: by it an app that was
    /// updated shows ticked, and a new entry knows its app at once.
    func testTheRunningAppsPlusOffersCarryTheirIdentifiers() throws {
        let candidates = ApplicationCandidate.running()
        let known = Dictionary(
            NSWorkspace.shared.runningApplications.compactMap { app in app.executableURL.map { ($0.path, app.bundleIdentifier) } },
            uniquingKeysWith: { first, _ in first }
        )
        let both = candidates.filter { known[$0.path] != nil }
        try XCTSkipIf(both.isEmpty, "no app with a Dock icon runs")
        for candidate in both {
            XCTAssertEqual(candidate.bundleIdentifier, known[candidate.path] ?? nil)
        }
    }

    /// The entries from before are read from disk once the watch starts (the launch): without
    /// that, an app that was updated before it ran once with this version is lost.
    func testTheStartOfTheWatchReadsTheIdentifiersThatAreMissing() {
        let saved = ApplicationIdentity.identifierOnDisk
        defer { ApplicationIdentity.identifierOnDisk = saved }
        let before = entry("/Applications/Before.app")
        list(before)
        ApplicationIdentity.identifierOnDisk = { $0 == "/Applications/Before.app" ? "com.example.before" : nil }
        let center = NotificationCenter()
        let watch = ApplicationIdentityWatch()
        defer { watch.stop(center: center) }
        watch.start(center: center, running: [])
        waitUntil { before.bundleID != nil }
        XCTAssertEqual(before.bundleID, "com.example.before")
    }

    /// And after an import of a file from before.
    func testAnImportReadsTheIdentifiersThatAreMissing() throws {
        let saved = ApplicationIdentity.identifierOnDisk
        defer { ApplicationIdentity.identifierOnDisk = saved }
        func options(_ applications: [Application]) -> Options {
            let options = Options()
            options.defaults = TestDefaults.make(for: self)
            options.readOptions()
            options.application.applications = EnhanceArray<Application>(withArray: applications, matchKey: "path")
            return options
        }
        let file = try SettingsFile.export(from: options([entry("/Applications/Before.app")]), bundleInfo: [:]).get()
        ApplicationIdentity.identifierOnDisk = { $0 == "/Applications/Before.app" ? "com.example.before" : nil }
        let mine = options([])
        XCTAssertTrue(SettingsFile.apply(try SettingsFile.read(file).get(), to: mine))
        func imported() -> Application? { return mine.application.applications.get(by: "/Applications/Before.app") }
        XCTAssertNotNil(imported())
        waitUntil { imported()?.bundleID != nil }
        XCTAssertEqual(imported()?.bundleID, "com.example.before")
    }

    /// The entry of Fusion's launcher, once the launcher is gone, is shown from Fusion itself.
    func testALaunchersEntryIsShownFromTheAppItStarts() {
        let savedExists = ApplicationLocation.fileExists
        defer { ApplicationLocation.fileExists = savedExists }
        ApplicationLocation.fileExists = { $0 == Fusion.bundle("2") }
        ApplicationLocation.copies = { $0 == Fusion.id ? [Fusion.bundle("2")] : [] }
        XCTAssertEqual(entry(Fusion.launcher, Fusion.launcherID).currentPath, Fusion.bundle("2"))
    }

    /// A stored path with a link in it is not read unasked (the link may lead to a folder macOS
    /// guards). Safari's place in the Applications folder is a link on every Mac so far.
    func testAPathWithALinkInItIsNotReadUnasked() throws {
        let safari = "/Applications/Safari.app"
        try XCTSkipUnless(StoredPathLinks.holdsLink(safari), "no link here")
        let saved = ApplicationIdentity.identifierOnDisk
        defer { ApplicationIdentity.identifierOnDisk = saved }
        let asked = expectation(description: "asked")
        asked.isInverted = true
        ApplicationIdentity.identifierOnDisk = { path in
            if path == safari { asked.fulfill() }
            return nil
        }
        list(entry(safari), entry("/Applications/Before.app"))
        let done = expectation(description: "read")
        ApplicationIdentity.readMissing { done.fulfill() }
        wait(for: [done], timeout: 10)
        wait(for: [asked], timeout: 0)
    }

    /// Lets the main queue run until `condition` holds, 5 s at most.
    private func waitUntil(_ condition: () -> Bool) {
        let end = Date(timeIntervalSinceNow: 5)
        while !condition(), Date() < end {
            RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }
}

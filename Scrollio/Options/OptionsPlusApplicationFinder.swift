//
//  OptionsPlusApplicationFinder.swift
//  Scrollio
//
//  Which app of this Mac a ring of Logi Options+ belongs to (`OptionsPlusRings`).
//
//  Options+ names an app by one word: on a Mac its bundle identifier ("com.apple.Safari": the
//  service that keeps the rings names the icons of running apps so), on Windows the name of its
//  program. Both are taken here, and an app's own name too. Of several copies with one
//  identifier (Photoshop 2025 and 2026) it is the one macOS opens for it, and the sheet shows
//  its name. By a name an app is only found when it is clear: exactly one app has it.
//
//  Asks macOS for the apps with an identifier and lists the Applications folders, which needs no
//  permission. Not for the main thread. Under XCTest there are no apps (`ApplicationLocation`,
//  `installed`): a test says which there are.
//

import Foundation

struct OptionsPlusApplicationFinder {

    /// The apps macOS knows by an identifier.
    var copies: (String) -> [String] = { ApplicationLocation.copies($0) }
    /// The apps in the Applications folders.
    var installed: () -> [String] = { AppRuntime.isRunningXCTest ? [] : installedApplications() }
    var hasProgram: (_ application: String, _ name: String) -> Bool = { application, name in
        FileManager.default.fileExists(atPath: application + "/Contents/MacOS/" + name)
    }
    var identifier: (String) -> String? = { path in
        mayLook(at: path) ? ApplicationIdentity.identifierOnDisk(path) : nil
    }
    /// The app's name as macOS shows it, as Apps has it.
    var shownName: (String) -> String? = { mayLook(at: $0) ? Utils.getApplicationName(fromPath: $0) : nil }

    /// The rings with their apps: every app is looked for among one list.
    func rings(_ stored: [OptionsPlusRings.Stored]) -> OptionsPlusRings {
        var list: [String]?
        return OptionsPlusRings(stored) { names in
            find(names) {
                let apps = list ?? installed()
                list = apps
                return apps
            }
        }
    }

    private func find(_ names: OptionsPlusRings.Names, among installed: () -> [String]) -> OptionsPlusRings.Finding {
        func only(_ paths: [String]) -> OptionsPlusRings.Finding {
            return paths.count == 1 ? .app(application(at: paths[0])) : .unclear
        }
        var isMissing = false
        for name in names.names where !name.contains("/") {
            if Self.canBeAnIdentifier(name) {
                // (macOS names the one it opens first.)
                if let path = copies(name).first { return .app(application(at: path, bundleID: name)) }
                // ("draw.io" can be a program's name; one with three parts is an identifier.)
                isMissing = isMissing || name.split(separator: ".").count > 2
            }
            let named = apps(named: name, among: installed())
            if !named.isEmpty { return only(named) }
            let withProgram = installed().filter { hasProgram($0, name) }
            if !withProgram.isEmpty { return only(withProgram) }
        }
        // The name it shows, only as it stands.
        if let shown = names.shown, !shown.contains("/") {
            let named = apps(named: shown, among: installed())
            if !named.isEmpty { return only(named) }
        }
        return isMissing ? .notHere : .unclear
    }

    private func application(at path: String, bundleID: String? = nil) -> OptionsPlusRings.Application {
        return .init(path: path, bundleID: identifier(path) ?? bundleID, name: shownName(path))
    }

    private func apps(named name: String, among installed: [String]) -> [String] {
        let file = name.lowercased().hasSuffix(".app") ? name : name + ".app"
        return installed.filter { ($0 as NSString).lastPathComponent.compare(file, options: .caseInsensitive) == .orderedSame }
    }

    /// Safari's place, as macOS names it for the running app and for its identifier: the link in
    /// the Applications folder leads there. (The rest of /System/Volumes holds the user's own
    /// folders too.)
    private static func isOfTheSystem(_ path: String) -> Bool {
        return path.hasPrefix("/System/Volumes/Preboot/Cryptexes/App/System/Applications/") && !path.contains("/../")
    }

    /// Whether the app or file at `path` may be looked at unasked, for its icon and identifier:
    /// macOS asks nobody for it.
    static func mayLook(at path: String) -> Bool {
        return ApplicationIdentity.mayRead(path) || isOfTheSystem(path)
    }

    /// Whether there is nothing at `path` any more. Said only where macOS asks nobody for the
    /// look: anything in the user's own folders and on another disk counts as there, but not
    /// what is in the home folder of somebody this Mac does not have (settings that came from
    /// another Mac).
    static func isKnownToBeMissing(
        _ path: String, homeDirectory: String = NSHomeDirectory(), exists: (String) -> Bool = { ApplicationLocation.fileExists($0) }
    ) -> Bool {
        guard path.hasPrefix("/"), !path.contains("/../") else { return false }
        if mayLook(at: path) { return !exists(path) }
        let parts = path.split(separator: "/")
        guard !path.hasPrefix(homeDirectory + "/"), let first = parts.first, !["Volumes", "System", "Network"].contains(String(first)) else { return false }
        guard first == "Users" else { return !exists(path) }
        return parts.count > 1 && parts[1] != "Shared" && !exists("/Users/" + parts[1])
    }

    /// "com.apple.Safari": letters, digits, "-" and "_" between at least one ".".
    static func canBeAnIdentifier(_ name: String) -> Bool {
        let parts = name.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 1 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        }
    }

    /// The apps in the Applications folders and in the folders right in them.
    static func installedApplications(homeDirectory: String = NSHomeDirectory()) -> [String] {
        func entries(of folder: String) -> [String] {
            return ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted().filter { !$0.hasPrefix(".") }.map { folder + "/" + $0 }
        }
        var apps = ["/System/Library/CoreServices/Finder.app"]
        for folder in ["/Applications", "/System/Applications", homeDirectory + "/Applications"] {
            for entry in entries(of: folder) {
                if entry.hasSuffix(".app") {
                    apps.append(entry)
                } else if !StoredPathLinks.holdsLink(entry) {
                    apps += entries(of: entry).filter { $0.hasSuffix(".app") }
                }
            }
        }
        return apps
    }
}

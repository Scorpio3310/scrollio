//
//  OptionsPlusApplicationFinder.swift
//  Scrollio
//
//  Which app of this Mac a ring of Logi Options+ belongs to (`OptionsPlusRings`).
//
//  Options+ names an app by one word: on a Mac its bundle identifier ("com.apple.Safari": the
//  service that keeps the rings names the icons of running apps so), on Windows the name of its
//  program. Both are taken here, and an app's own name too. An app is only found when it is
//  clear: one app has the name. Of several copies with one identifier it is the one in the
//  Applications folders; "Xcode.app" and "Xcode-beta.app" share one there, and neither is
//  guessed.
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
    var homeDirectory = NSHomeDirectory()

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

    private func find(_ names: OptionsPlusRings.Names, among installed: () -> [String]) -> OptionsPlusRings.Application? {
        for name in names.names where !name.contains("/") {
            if Self.canBeAnIdentifier(name) {
                let copies = self.copies(name)
                if !copies.isEmpty { return onlyOne(of: copies).map { application(at: $0, bundleID: name) } }
            }
            let named = apps(named: name, among: installed())
            if !named.isEmpty { return onlyOne(of: named).map { application(at: $0) } }
            let withProgram = installed().filter { hasProgram($0, name) }
            if !withProgram.isEmpty { return onlyOne(of: withProgram).map { application(at: $0) } }
        }
        // The name it shows, only as it stands.
        guard let shown = names.shown, !shown.contains("/") else { return nil }
        return onlyOne(of: apps(named: shown, among: installed())).map { application(at: $0) }
    }

    private func application(at path: String, bundleID: String? = nil) -> OptionsPlusRings.Application {
        return .init(path: path, bundleID: identifier(path) ?? bundleID)
    }

    private func apps(named name: String, among installed: [String]) -> [String] {
        let file = name.lowercased().hasSuffix(".app") ? name : name + ".app"
        return installed.filter { ($0 as NSString).lastPathComponent.compare(file, options: .caseInsensitive) == .orderedSame }
    }

    /// The one app all of them are: copies with one file name, in the Applications folders if
    /// any is there.
    private func onlyOne(of paths: [String]) -> String? {
        let inFolders = paths.filter { ScrollUtils.mayLookIntoBundle(atPath: $0, homeDirectory: homeDirectory) || Self.isOfTheSystem($0) }
        let candidates = inFolders.isEmpty ? paths : inFolders
        guard Set(candidates.map { ($0 as NSString).lastPathComponent }).count == 1 else { return nil }
        return candidates.first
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

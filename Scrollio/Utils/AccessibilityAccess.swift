//
//  AccessibilityAccess.swift
//  Scrollio
//  The access Scrollio needs from macOS, and the words for it.
//
//  Scrollio reads and changes the mouse and keyboard events of every app, so it needs the
//  access for all apps. Up to macOS 27.2 that is a switch in Privacy & Security ›
//  Accessibility. From macOS 27.3 the same permission is listed under "System & App
//  Protection Override", and an app is added there in one of two ways: "Override System
//  Protections" (all apps, with the red "Your Mac will not be able to protect your data"
//  sheet) or "Choose Apps" (only the apps chosen for it, each "Always" or "Ask First").
//
//  `AXIsProcessTrusted` is true for both ways. With chosen apps only, Scrollio's scroll tap
//  sees the events of those apps alone, its button tap sees none, and macOS does not let it
//  post events, so nothing is smoothed anywhere (macOS 27.3, tried in a virtual machine).
//  That is counted as not allowed: the cores do not start, and the Welcome Guide, General
//  and the menu bar menu ask for the access to all apps, saying that only some apps are
//  allowed. macOS 27.3 answers the question for all apps with
//  `kAXTrustedCheckTargetAllApplications`; before 27.3 there is only one kind of access.
//
//  What a user reads on macOS 27.3 names the new list and its steps: a key of
//  `AccessText.overrideKeys` has a second string under the same key with "-override" at
//  its end, which `AccessText.key` picks there. Under XCTest the words are those up to
//  macOS 27.2 on every macOS, so a test reads the same anywhere; a test of the new words
//  sets `AccessText.overrideList` and puts it back.
//

import Foundation

/// How far macOS lets Scrollio control other apps.
enum AccessibilityAccess: Equatable {
    /// Not in the list, or switched off there.
    case missing
    /// macOS 27.3 and later: allowed for the apps chosen for Scrollio only ("Choose Apps").
    case someApps
    /// Allowed for every app: what Scrollio needs.
    case allApps

    /// Scrollio's cores may run: they need every app.
    var letsScrollioRun: Bool {
        return self == .allApps
    }

    /// - Parameters:
    ///   - trusted: `AXIsProcessTrusted`, which is also true for some apps only.
    ///   - trustedForAllApps: macOS 27.3 and later: whether the access is for all apps;
    ///     nil before 27.3, where there is no other kind.
    static func classify(trusted: Bool, trustedForAllApps: Bool?) -> AccessibilityAccess {
        guard trusted else { return .missing }
        guard let allApps = trustedForAllApps else { return .allApps }
        return allApps ? .allApps : .someApps
    }

    /// macOS 27.3 and later, where the permission is listed under "System & App Protection
    /// Override" and can be given for some apps only.
    static var usesOverrideList: Bool {
        if #available(macOS 27.3, *) {
            return true
        }
        return false
    }
}

/// The strings that speak of the permission, as the macOS in use names it.
enum AccessText {

    /// The macOS in use lists the permission as "System & App Protection Override" (macOS
    /// 27.3 and later; the picture of the Welcome Guide follows it too). Off under XCTest.
    static var overrideList = AppRuntime.isRunningXCTest ? false : AccessibilityAccess.usesOverrideList

    /// Keys whose string names the Accessibility list or its steps, and which have a second
    /// string for "System & App Protection Override" (the key with `overrideSuffix`).
    static let overrideKeys: Set<String> = [
        "intro-access-title",
        "intro-access-text",
        "intro-access-todo-detail",
        "intro-access-waiting",
        "intro-access-waiting-detail",
        "intro-access-picture",
        "intro-open-settings-button",
        "intro-status-granted",
        "intro-help-text",
        "general-accessibility",
        "general-cannot-post-events-hint",
        "status-menu-allow-access",
        "status-menu-open-accessibility-settings",
        "status-menu-title-needs-access",
        "status-item-needs-access",
        "toast-accessibility-lost",
    ]

    static let overrideSuffix = "-override"

    /// The key to look up for `key`: its "-override" string on macOS 27.3 and later, when it
    /// has one; `key` itself otherwise. Pure.
    static func key(_ key: String, overrideList: Bool = AccessText.overrideList) -> String {
        guard overrideList, overrideKeys.contains(key) else { return key }
        return key + overrideSuffix
    }

    /// The string of `key` for the macOS in use.
    static func localized(_ key: String) -> String {
        return NSLocalizedString(Self.key(key), comment: "")
    }
}

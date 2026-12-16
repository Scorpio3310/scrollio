//
//  AccessibilityAccessTests.swift
//  ScrollioTests
//
//  The access Scrollio needs from macOS (all apps), and the words for it on macOS 27.3,
//  where the permission is listed as "System & App Protection Override" and can be given
//  for some apps only.
//

import XCTest
@testable import Scrollio_Debug

final class AccessibilityAccessTests: XCTestCase {

    /// macOS 27.3: with "Choose Apps" `AXIsProcessTrusted` says yes, but Scrollio's button
    /// tap sees nothing, its scroll tap only the chosen apps, and it may post no events (tried
    /// in a virtual machine). The cores started, and nothing was smoothed anywhere. Only an
    /// access for all apps lets Scrollio run.
    func testOnlyAnAccessForAllAppsLetsScrollioRun() {
        XCTAssertEqual(AccessibilityAccess.classify(trusted: false, trustedForAllApps: nil), .missing)
        XCTAssertEqual(AccessibilityAccess.classify(trusted: false, trustedForAllApps: false), .missing)
        XCTAssertEqual(AccessibilityAccess.classify(trusted: false, trustedForAllApps: true), .missing)
        XCTAssertEqual(AccessibilityAccess.classify(trusted: true, trustedForAllApps: false), .someApps)
        XCTAssertEqual(AccessibilityAccess.classify(trusted: true, trustedForAllApps: true), .allApps)
        // Before macOS 27.3 there is one kind of access.
        XCTAssertEqual(AccessibilityAccess.classify(trusted: true, trustedForAllApps: nil), .allApps)
        XCTAssertFalse(AccessibilityAccess.someApps.letsScrollioRun)
        XCTAssertFalse(AccessibilityAccess.missing.letsScrollioRun)
        XCTAssertTrue(AccessibilityAccess.allApps.letsScrollioRun)
    }

    /// The access is asked for in one place: every check of the app goes through it, so an
    /// access for some apps only counts as missing everywhere (the cores, the menu, General,
    /// the Welcome Guide, the key recorder and the event taps' keepers). (Read from the
    /// sources: the live answer depends on the Mac the tests run on.)
    func testEveryCheckOfTheAccessGoesThroughTheAllAppsCheck() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let utils = try String(contentsOf: root.appendingPathComponent("Scrollio/Utils/Utils.swift"), encoding: .utf8)
        XCTAssertTrue(utils.contains("return accessibilityAccess().letsScrollioRun"))
        XCTAssertTrue(utils.contains("kAXTrustedCheckTargetAllApplications"))
        let interceptor = try String(contentsOf: root.appendingPathComponent("Scrollio/Utils/Interceptor.swift"), encoding: .utf8)
        XCTAssertTrue(interceptor.contains("isTrusted: { Utils.isHadAccessibilityPermissions() }"), "a keeper stops a tap that lost all apps")
    }

    // MARK: - Words

    func testTheOverrideWordsArePickedOnMacOS27Point3Only() {
        XCTAssertEqual(AccessText.key("intro-access-title", overrideList: true), "intro-access-title-override")
        XCTAssertEqual(AccessText.key("intro-access-title", overrideList: false), "intro-access-title")
        // A key with no second string stays as it is.
        XCTAssertEqual(AccessText.key("intro-access-todo", overrideList: true), "intro-access-todo")
        XCTAssertEqual(AccessText.key("general-pause", overrideList: true), "general-pause")
    }

    /// Under XCTest the words are those up to macOS 27.2 on every macOS, so the other tests
    /// read the same anywhere.
    func testTestsReadTheWordsUpToMacOS27Point2() {
        XCTAssertFalse(AccessText.overrideList)
        XCTAssertEqual(AccessText.localized("general-accessibility"), "Accessibility")
    }

    /// Every key that has a second string has it in the catalog, in English, and it is not
    /// the first one; none of them speaks of "Accessibility" any more.
    func testEveryOverrideStringIsInTheCatalogAndNamesTheNewList() {
        for key in AccessText.overrideKeys.sorted() {
            let first = NSLocalizedString(key, comment: "")
            let second = NSLocalizedString(key + AccessText.overrideSuffix, comment: "")
            XCTAssertNotEqual(first, key, "\(key) is in the catalog")
            XCTAssertNotEqual(second, key + AccessText.overrideSuffix, "\(key)-override is in the catalog")
            XCTAssertFalse(second.isEmpty, key)
            XCTAssertNotEqual(second, first, "\(key): the second string says it the way macOS 27.3 does")
            XCTAssertFalse(second.contains("Accessibility"), "\(key)-override: \(second)")
        }
    }

    func testTheWordsOnMacOS27Point3() {
        let saved = AccessText.overrideList
        AccessText.overrideList = true
        addTeardownBlock { AccessText.overrideList = saved }
        XCTAssertEqual(AccessText.localized("general-accessibility"), "System & App Protection Override")
        XCTAssertEqual(AccessText.localized("status-menu-title-needs-access"), "Scrollio needs System & App Protection Override")
        XCTAssertEqual(AccessText.localized("status-menu-allow-access"), "Allow System & App Protection Override…")
        XCTAssertEqual(AccessText.localized("status-menu-open-accessibility-settings"), "Open System Settings…")
        XCTAssertEqual(StatusMenu.titleText(.needsAccess, pauseEnd: nil), "Scrollio needs System & App Protection Override")
        XCTAssertEqual(
            AccessText.localized("toast-accessibility-lost"),
            "Scrollio stopped: it may no longer control all apps. It starts again as soon as you allow it."
        )
        XCTAssertEqual(WelcomeGuideAccessPicture.Style.current, .overrideList)
        // The words that do not name the list stay.
        XCTAssertEqual(AccessText.localized("intro-access-todo"), "Not allowed yet")
    }

    // MARK: - The picture of macOS 27.3

    /// The list of macOS 27.3 has no switches: the pointer goes to + under the list, and
    /// Scrollio's row comes in after the click.
    func testThePictureOfTheOverrideListClicksPlus() {
        typealias Picture = WelcomeGuideAccessPicture
        let target = Picture.pointerTarget(.overrideList)
        XCTAssertLessThan(hypot(target.x - Picture.plusCenter.x, target.y - Picture.plusCenter.y), 3)
        XCTAssertGreaterThan(target.y, Picture.listRect.maxY, "under the list")
        let arrived = Picture.frame(at: 1.35, style: .overrideList)
        XCTAssertLessThan(hypot(arrived.pointer.x - target.x, arrived.pointer.y - target.y), 1)
        XCTAssertEqual(Picture.frame(at: 0.2, style: .overrideList).switchOn, 0, "no row yet")
        XCTAssertEqual(Picture.frame(at: 2.5, style: .overrideList).switchOn, 1, "Scrollio's row is there")
        // Up to macOS 27.2 the pointer goes to the switch, as before.
        XCTAssertEqual(Picture.pointerTarget(.switches), Picture.pointerTarget)
        XCTAssertEqual(Picture(frame: .zero, style: .overrideList).style, .overrideList)
    }
}

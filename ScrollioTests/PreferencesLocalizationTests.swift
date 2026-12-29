import XCTest
@testable import Scrollio_Debug

/// Strings of the preferences panes, the window and its kit, the menus and the Introduction
/// window must exist in every shipped locale and never fall back to the raw key, and a
/// string that code formats must take the arguments its call site passes. Several keys are
/// built from variables in code, so a missing one would only show up as the key itself in
/// the UI.
final class PreferencesLocalizationTests: XCTestCase {

    /// The languages of the app besides English, each with the plural forms it needs
    /// (`scripts/localize.py` has the same table; `knownRegions` of the project the same
    /// languages).
    static let languages: [String: Set<String>] = [
        "de": ["one", "other"], "fr": ["one", "other"], "es": ["one", "other"], "it": ["one", "other"],
        "pt-BR": ["one", "other"], "nl": ["one", "other"], "tr": ["one", "other"],
        "pl": ["one", "few", "many", "other"], "ru": ["one", "few", "many", "other"],
        "sl": ["one", "two", "few", "other"],
        "ja": ["other"], "ko": ["other"], "zh-Hans": ["other"], "zh-Hant": ["other"],
    ]

    /// English and every language the catalogs have a translation in. One translated string
    /// makes a language count: then every other one must be there too. (A language nobody
    /// has translated yet is not in the app: the build makes no folder for it.)
    static let locales: [String] = {
        let catalogs = [StringCatalog.localizable, .main].compactMap { $0 }
        return ["en"] + languages.keys.sorted().filter { language in
            catalogs.contains { $0.strings.values.contains { $0.texts[language] != nil } }
        }
    }()

    /// Every language of the list is in the app: `locales` is what the catalogs hold, so a
    /// language that vanished from both of them would be missed by every other test here.
    func testEveryLanguageOfTheListIsTranslated() {
        XCTAssertEqual(Set(Self.locales), Set(Self.languages.keys).union(["en"]))
    }

    // MARK: - Keys, per area
    // Each task edits only the arrays of its own area; `keys` is their union.

    /// Mouse pane.
    static let mouseKeys = [
        "mouse-tab-title", "mouse-header-any-mouse", "mouse-header-any-mouse-detail",
        "mouse-header-connected", "mouse-header-connected-several",
        "mouse-battery-about", "mouse-battery-full", "mouse-battery-good", "mouse-battery-low",
        "mouse-battery-critical", "mouse-battery-not-charging", "mouse-battery-accessibility",
        "mouse-battery-accessibility-charging",
        "mouse-macos-header", "mouse-macos-tracking-speed", "mouse-macos-tracking-speed-hint",
        "mouse-macos-tracking-speed-slow", "mouse-macos-tracking-speed-fast", "mouse-macos-tracking-speed-value",
        "mouse-precise-pointer-header", "mouse-precise-pointer-speed", "mouse-precise-pointer-speed-hint",
        "mouse-precise-pointer-slow", "mouse-precise-pointer-fast",
        "mouse-macos-acceleration", "mouse-macos-acceleration-hint",
        "mouse-wheel-managed", "mouse-wheel-managed-hint",
        "mouse-pointer-header", "mouse-pointer-speed", "mouse-pointer-speed-hint", "mouse-pointer-speed-slower",
        "mouse-pointer-speed-faster", "mouse-pointer-speed-value",
        "mouse-wheel-label", "mouse-wheel-mode-label", "mouse-wheel-mode-smartshift", "mouse-wheel-mode-ratchet",
        "mouse-wheel-mode-free-spin", "mouse-wheel-mode-smartshift-hint", "mouse-wheel-mode-ratchet-hint",
        "mouse-wheel-mode-free-spin-hint", "mouse-wheel-sensitivity-label", "mouse-wheel-sensitivity-hint",
        "mouse-wheel-sensitivity-later", "mouse-wheel-sensitivity-sooner",
        "mouse-wheel-high-resolution", "mouse-wheel-high-resolution-hint", "mouse-wheel-high-resolution-whole-clicks-hint",
        "mouse-wheel-force-label",
        "mouse-wheel-force-hint", "mouse-wheel-force-soft", "mouse-wheel-force-firm", "mouse-wheel-readback-one",
        "mouse-haptics-header", "mouse-haptics", "mouse-haptics-hint", "mouse-haptics-strength",
        "mouse-haptics-strength-hint", "mouse-haptics-strength-light", "mouse-haptics-strength-strong",
        "mouse-press-force", "mouse-press-force-hint", "mouse-press-force-light", "mouse-press-force-firm",
        "mouse-value-on", "mouse-value-off",
        "mouse-readback-sending", "mouse-readback-refused", "mouse-readback-no-answer", "mouse-readback-not-kept",
        "mouse-readback-changed", "mouse-managed-off-note", "mouse-not-on-mouse-note", "mouse-send-again",
        "mouse-send-again-help",
        // The line under the card while Logi Options+ or another of Logitech's apps runs
        // (also the Buttons pane's).
        "logi-other-app-running", "logi-other-apps-running",
        // The recorder's line when no press arrives while such an app runs
        "logi-other-app-takes-button",
        "mouse-mice-header", "mouse-mice-use-scrollio", "mouse-mice-left-to-macos", "mouse-mice-usb",
        "mouse-mice-bluetooth", "mouse-mice-left-hint", "mouse-mice-left-logitech-hint", "mouse-mice-not-connected",
        "mouse-mice-forget", "mouse-mice-forget-help", "mouse-mice-unnamed", "mouse-mice-note",
    ]

    /// Scrolling pane.
    static let scrollingKeys = [
        "scrolling-smooth", "scrolling-smooth-hint",
        "scrolling-feel-label", "scrolling-feel-direct", "scrolling-feel-quick", "scrolling-feel-smooth",
        "scrolling-feel-glide", "scrolling-feel-float", "scrolling-feel-direct-hint", "scrolling-feel-quick-hint",
        "scrolling-feel-smooth-hint", "scrolling-feel-glide-hint", "scrolling-feel-float-hint",
        "scrolling-feel-custom-hint",
        "scrolling-speed-label", "scrolling-speed-hint", "scrolling-speed-shorter", "scrolling-speed-farther",
        "scrolling-reverse", "scrolling-reverse-hint",
        "scrolling-reverse-sideways", "scrolling-reverse-sideways-hint",
        "scrolling-advanced", "scrolling-glide-time-label", "scrolling-glide-time-hint",
        "scrolling-step-label", "scrolling-step-hint",
        "scrolling-trackpad-events", "scrolling-trackpad-events-hint",
        "scrolling-trackpad-events-old-macos-hint",
        "scrolling-reverse-zoom", "scrolling-reverse-zoom-hint",
        "scrolling-keys-header", "scrolling-key-faster", "scrolling-key-faster-hint",
        "scrolling-key-slower", "scrolling-key-slower-hint", "scrolling-key-zoom", "scrolling-key-zoom-hint",
        "scrolling-key-sideways", "scrolling-key-sideways-hint", "scrolling-key-pause", "scrolling-key-pause-hint",
        "scrolling-key-clear-for", "scrolling-key-none", "scrolling-keys-smoothing-off", "scrolling-reset", "scrolling-reset-undo",
        "scrolling-undo-reset",
        "scrolling-speed-value", "scrolling-glide-time-shorter", "scrolling-glide-time-longer",
        "scrolling-step-smaller", "scrolling-step-larger", "key-recorder-waiting-single-key",
        // The thumb wheel: its group here, its names and lines (also the Buttons pane's row).
        "thumb-wheel-title",
        "thumb-wheel-function-scroll", "thumb-wheel-function-zoom", "thumb-wheel-function-tabs",
        "thumb-wheel-function-desktops", "thumb-wheel-function-back-forward", "thumb-wheel-function-volume",
        "thumb-wheel-function-scroll-hint", "thumb-wheel-function-zoom-hint", "thumb-wheel-function-tabs-hint",
        "thumb-wheel-function-desktops-hint", "thumb-wheel-function-back-forward-hint",
        "thumb-wheel-function-volume-hint",
        "scrolling-thumb-wheel-function", "scrolling-thumb-wheel-speed",
        "scrolling-thumb-wheel-speed-hint-scroll", "scrolling-thumb-wheel-speed-hint-steps",
        "scrolling-thumb-wheel-speed-hint-smoothing-off",
        "scrolling-thumb-wheel-reverse", "scrolling-thumb-wheel-reverse-hint-scroll",
        "scrolling-thumb-wheel-reverse-hint-zoom", "scrolling-thumb-wheel-reverse-hint-tabs",
        "scrolling-thumb-wheel-reverse-hint-desktops", "scrolling-thumb-wheel-reverse-hint-back-forward",
        "scrolling-thumb-wheel-reverse-hint-volume", "scrolling-thumb-wheel-follow",
        "scrolling-thumb-wheel-follow-hint", "scrolling-thumb-wheel-speed-hint-follow", "scrolling-thumb-wheel-note",
    ]

    /// Buttons pane: the card, the list and its rows, the action menu, "Which Button Is
    /// This?", the ⓘ popovers and the Open App or File popover.
    static let buttonsKeys = [
        "buttons-trigger-left", "buttons-trigger-right", "buttons-trigger-middle", "buttons-trigger-back",
        "buttons-trigger-forward", "buttons-trigger-number", "buttons-trigger-gesture", "buttons-trigger-mode-shift",
        "buttons-trigger-thumb-panel", "buttons-trigger-pointer-speed",
        "buttons-trigger-logitech", "buttons-trigger-logitech-twin", "buttons-trigger-key",
        "buttons-trigger-choice-choose", "buttons-trigger-choice-several", "buttons-trigger-choice-mouse",
        "buttons-trigger-choice-item", "buttons-trigger-choice-replaced", "buttons-trigger-choice-show",
        "buttons-header-your-mouse", "buttons-header-count", "buttons-header-none",
        "buttons-header-recording", "buttons-header-recording-hint",
        "buttons-header-find-hint", "buttons-header-find-this-one", "buttons-header-answer", "buttons-note-extra-button",
        "buttons-header-recording-hint-gesture", "buttons-gesture-needs-mouse-button",
        "buttons-gesture-needs-mouse-button-detail",
        "buttons-empty-title", "buttons-empty-hint", "buttons-list-label",
        "buttons-note-gesture-navigation", "buttons-note-hold-action", "buttons-note-precise-pointer",
        "buttons-note-scroll-key", "buttons-note-conflict", "buttons-note-contended", "buttons-note-bluetooth",
        "buttons-note-standard-button", "buttons-note-standard-button-no-pulse", "buttons-scroll-key-title", "buttons-scroll-key-detail",
        "buttons-problem-info", "buttons-checking", "buttons-undo-remove", "buttons-show-gesture-settings", "buttons-thumb-wheel-settings",
        "buttons-note-drag-scroll", "buttons-note-auto-scroll",
        "buttons-undo-change-action", "buttons-undo-rename", "buttons-undo-which-button", "buttons-undo-clear-action", "buttons-clear-action",
        "buttons-trigger-placed", "buttons-header-place-this-one", "buttons-place-title", "buttons-place-help",
        "buttons-press-click", "buttons-press-double-click", "buttons-press-hold", "buttons-trigger-press-kind",
        "buttons-undo-press-kind",
        "buttons-own-gestures", "buttons-note-gesture-navigation-own", "buttons-undo-own-gestures",
        "buttons-place-gesture", "buttons-place-thumb-panel", "buttons-place-back", "buttons-place-forward",
        "buttons-place-mode-shift", "buttons-place-middle", "buttons-place-none", "buttons-place-used-by",
        "buttons-place-in-list", "buttons-header-not-on-this-mouse", "buttons-note-key-gesture-navigation",
        "button_conflict_title", "button_conflict_detail", "button_contended_title", "button_contended_detail",
        "button_standard_mouse_alias_title", "button_standard_mouse_alias_detail",
        "button_ble_hidpp_unstable_title", "button_ble_hidpp_unstable_detail", "button_use_native_mouse",
        "unbound", "custom-recording-prompt", "custom-shortcut", "open-target-action",
        "mouseGestureNavigation", "gesture-navigation-menu-tooltip",
        "categoryMouseScroll", "categoryLogiActions", "categoryFinderActions",
        "categoryPointer", "pointerPrecise",
        "open-target-title", "open-target-empty-primary", "open-target-empty-secondary",
        "open-target-arguments-placeholder", "open-target-stale-warning", "open-target-cancel", "open-target-done",
        "open-target-placeholder-stale", "open-target-arguments-label", "open-target-arguments-optional-suffix",
        "open-target-empty-tooltip", "open-target-filled-tooltip", "open-target-clear-tooltip",
        "open-target-panel-message", "open-target-panel-prompt",
        // "Open Web Address…" and "Run Shortcut"
        "open-target-address-action", "open-target-address-title", "open-target-address-placeholder",
        "open-target-address-hint", "open-target-address-opens", "open-target-address-invalid",
        "open-target-address-file", "open-target-shortcut-action", "open-target-shortcut-loading",
        "open-target-shortcut-none", "open-target-shortcut-unavailable",
        "appExposeApps", "categoryMissionControlAndSpaces",
        // The actions of Media, Display and Move & Resize, Full Screen, Notification Center,
        // Control Center and Smart Zoom (ListedActionsTests).
        "categoryMoveAndResize", "windowFill", "windowCenter", "windowLeftHalf", "windowRightHalf",
        "windowTopHalf", "windowBottomHalf", "windowPreviousSize", "toggleFullScreen",
        "notificationCenter", "controlCenter", "smartZoom",
        "categoryMedia", "mediaPlayPause", "mediaNextTrack", "mediaPreviousTrack", "volumeMute", "volumeUp", "volumeDown",
        "categoryDisplay", "brightnessUp", "brightnessDown",
        "key-recorder-waiting-combination", "key-recorder-waiting-adaptive", "buttons-recorder-waiting-gesture",
        "key-recorder-left-right-refused", "key-recorder-left-refused", "key-recorder-secure-input",
        "key-recorder-name", "key-recorder-name-placeholder", "key-recorder-icon", "key-recorder-icon-search",
        "key-recorder-icon-use-character", "key-recorder-icon-no-match", "key-recorder-icon-no-match-hint",
        "key-recorder-done", "buttons-edit-row", "key-recorder-icon-emoji", "key-recorder-keys", "key-recorder-keys-change", "key-recorder-keys-none", "key-recorder-keys-press",
        "key-recorder-icon-search-short", "key-recorder-icon-your-picture", "key-recorder-icon-none",
        "key-recorder-icon-group-design", "key-recorder-icon-group-other", "key-recorder-icon-picture-refused", "key-recorder-icon-picture-too-large",
        "key-recorder-icon-group-arrows", "key-recorder-icon-group-editing", "key-recorder-icon-group-files",
        "key-recorder-icon-group-common", "key-recorder-icon-group-media", "key-recorder-icon-group-tools",
        "open-target-mode-label", "open-target-mode-open", "open-target-mode-open-tooltip",
        "open-target-mode-run", "open-target-mode-run-tooltip",
        "Press ESC to cancel recording", "button-recording-duplicate-hint",
        "buttons-recorder-in-list", "buttons-recorder-own-button", "buttons-recorder-own-key", "buttons-undo-add",
        // The keys whose legend is a word
        "key-name-caps-lock", "key-name-page-up", "key-name-page-down", "key-name-home", "key-name-end", "key-name-keypad",
        "key-name-keypad-clear",
        "key-recorder-needs-access-hint", "key-recorder-could-not-start", "key-recorder-try-again", "key-recorder-paused",
        "key-recorder-button-taken", "key-recorder-button-taken-by",
        "buttons-default", "buttons-default-back", "buttons-default-forward", "buttons-default-middle",
        "buttons-default-mode-shift", "buttons-default-own", "buttons-default-click", "buttons-list-other",
        "buttons-default-with", "buttons-default-effect-back", "buttons-default-effect-forward", "buttons-default-effect-middle",
        "buttons-trigger-choice-recorded-replaces",
        "buttons-default-runs-another", "buttons-default-caught", "buttons-default-key-own",
        "buttons-show-ring-settings", "buttons-show-in-app-part",
        "buttons-default-good-for-both", "buttons-default-good-for-gestures", "buttons-default-good-for-ring",
    ]

    /// Gestures pane and its gesture controls.
    static let gesturesKeys = [
        "gestures-desktops-header", "gestures-desktops-speed", "gestures-desktops-speed-hint", "gestures-desktops-speed-macos",
        "gestures-desktops-speed-fast", "gestures-desktops-speed-faster", "gestures-desktops-speed-instant",
        "gesture-direction-up", "gesture-direction-down",
        "gesture-direction-left", "gesture-direction-right", "gesture-direction-click", "gesture-action-none",
        "gesture-recorder-waiting", "gesture-recorder-refused",
        "gesture-invert-horizontal", "gesture-freeze-pointer",
        "gesture-mode-discrete", "gesture-mode-interactive",
        "gesture-mode-interactive-unavailable", "gesture-follow-horizontal-value",
        "gestures-tab-title", "gesture-mode-label", "gesture-mode-discrete-description",
        "gesture-mode-interactive-description", "gesture-invert-horizontal-hint", "gesture-freeze-pointer-hint",
        "gesture-tracking-speed-label", "gesture-tracking-speed-hint", "gesture-tracking-speed-hint-discrete",
        "gesture-tracking-speed-slower", "gesture-tracking-speed-faster",
        "gestures-gesture-button", "gestures-gesture-button-none", "gestures-gesture-button-bound", "gestures-gesture-button-one",
        "gestures-gesture-button-set-up",
        "gestures-trigger-choice-record", "gestures-undo-choose-button", "gestures-directions-header", "gestures-directions-hint",
        "gestures-behaviour-header", "gestures-logitech-header",
        "mouse-gesture-device-tracking", "mouse-gesture-device-tracking-hint", "mouse-gesture-device-tracking-unavailable",
        "mouse-gesture-haptics", "mouse-gesture-haptics-hint", "mouse-gesture-haptics-unavailable",
        "gestures-haptics-off-under-mouse", "gestures-open-mouse", "gestures-undo-reset",
        "gesture-freeze-pointer-mouse-holds", "gesture-freeze-pointer-mouse-holds-some",
        "gesture-follow-actions-label", "gesture-follow-actions-note",
        "gesture-follow-actions-hint-one", "gesture-follow-actions-hint-several",
        "gesture-follow-actions-hint-none", "gesture-follow-actions-hint-discrete",
        "gesture-follow-action-value", "gesture-follow-apps-value",
        "gesture-follow-once-macos", "gesture-follow-once-gesture-off", "gesture-follow-once-show-desktop-off",
        // A button's own gestures: "Button to hold" and the sheet "Own Gestures…"
        "gestures-trigger-choice-own", "gestures-own-offer", "gestures-own-it", "gestures-own-each",
        "gestures-own-one", "gestures-own-several", "gestures-own-title", "gestures-own-title-app",
        "gestures-own-shared", "gestures-own-shared-on", "gestures-own-shared-off", "gestures-own-place-app",
        "gestures-own-note", "gestures-own-cancel", "gestures-own-done",
    ]

    /// Apps pane and an app's page.
    static let appsKeys = [
        "apps-limit", "apps-limit-hint", "apps-list-header", "apps-choose-in-finder", "apps-open-panel-prompt",
        "apps-undo-remove",
        "apps-detail-inherit-on", "apps-detail-inherit-off", "apps-limit-empty",
        "apps-detail-ring-general", "apps-detail-ring-general-on", "apps-detail-ring-general-off",
        "apps-detail-part-scrolling", "apps-detail-part-buttons", "apps-detail-part-ring", "apps-detail-parts",
        "apps-mark-scrolling", "apps-mark-buttons", "apps-mark-ring",
        "apps-detail-part-gestures", "apps-mark-gestures",
        "apps-detail-gestures-general", "apps-detail-gestures-general-on", "apps-detail-gestures-general-off",
        "apps-buttons-empty", "apps-buttons-list-label", "apps-buttons-note", "apps-buttons-note-empty", "apps-buttons-everywhere",
        "apps-buttons-everywhere-own-gestures",
        "apps-buttons-add-mouse", "apps-buttons-add-record", "apps-buttons-add-general", "apps-buttons-add-general-item",
        "apps-detail-allowlist-note",
        "apps-buttons-undo-remove-thumb-wheel", "apps-buttons-undo-add-thumb-wheel",
        "apps-trigger-only-in", "apps-buttons-note-thumb-wheel",
        "apps-detail-thumb-wheel-shared",
        "apps-trigger-own-ring", "apps-trigger-own-rings", "apps-trigger-own-gestures", "apps-trigger-own-gestures-each",
        "apps-detail-ring-suggested-empty-on-purpose-other",
        "apps-trigger-only-in-each", "apps-trigger-app-with",
        "apps-buttons-remove-all", "apps-gestures-copy", "apps-ring-copy", "apps-ring-use-suggested", "apps-scrolling-copy",
        "apps-part-undo", "apps-undo-remove-buttons", "apps-undo-copy-gestures", "apps-undo-copy-ring",
        "apps-undo-use-suggested", "apps-undo-copy-scrolling",
        "apps-ring-layout-empty-other", "apps-ring-layout-would-empty-other",
        "apps-add-suggested-ring",
        "apps-trigger-everywhere", "apps-trigger-only-here", "apps-trigger-mixed", "apps-trigger-none",
        "apps-trigger-show-in-buttons",
        "apps-summary-own", "apps-summary-scrolling", "apps-summary-buttons-other",
        "apps-summary-thumb-wheel", "apps-summary-gestures", "apps-summary-ring", "apps-summary-none",
        "apps-empty", "apps-show-in-finder",
        // Round 2 B1: "Scrolling in Safari"
        "apps-detail-scrolling-choice", "apps-detail-scrolling-same", "apps-detail-scrolling-own",
        "apps-detail-scrolling-macos", "apps-detail-scrolling-macos-hint", "apps-undo-scrolling-choice", "apps-undo-ring-switch",
        "apps-buttons-same-as-other-apps",
        // Round 3 C4: the line that offers to add the app of "Settings for Safari…"
        "apps-not-on-list", "apps-add-named",
        // Round 4 D4: "Different in Safari and Figma" at the end of four panes
        "apps-different-in", "apps-different-more", "apps-different-show-apps",
    ]

    /// General pane, with what the About pane showed (the `about-*` keys).
    static let generalKeys = [
        "general-launch-at-login", "general-launch-at-login-hint", "general-launch-at-login-waiting",
        "general-login-approval", "general-open-login-items",
        "general-show-in-menu-bar", "general-show-in-menu-bar-hint",
        "general-paused-hint", "general-resume",
        // Round 4 D5: under "Scrollio is paused until 14:30"
        "general-paused-until-hint",
        // Under "Scrollio can't control apps"
        "general-cannot-post-events-hint",
        // Under "Smooth scrolling has stopped: reopen Scrollio"
        "general-no-display-frames-hint",
        "general-permissions-header", "general-accessibility", "general-accessibility-hint",
        "general-accessibility-hint-not-allowed",
        // macOS 27.3: the permission's name, and an access for some apps only
        "general-accessibility-override", "general-accessibility-hint-some-apps",
        "general-cannot-post-events-hint-override",
        "general-accessibility-allowed", "general-accessibility-not-allowed", "general-accessibility-open-settings",
        "general-input-monitoring", "general-input-monitoring-hint", "general-input-monitoring-off-line",
        "about-app-name", "about-tagline", "about-version", "about-credit", "about-welcome-guide",
        "about-welcome-guide-open", "about-welcome-guide-hint",
        "about-github", "about-github-hint", "about-github-open", "about-github-open-accessibility",
        "about-version-commit", "about-version-commit-date",
        "general-updates-header", "general-updates-automatic", "general-updates-automatic-hint",
        "general-updates-install", "general-updates-install-hint",
        "general-updates-check", "general-updates-check-now", "general-updates-last-checked",
        "general-updates-never-checked", "general-updates-waiting", "general-updates-waiting-hint",
        "general-updates-show", "general-updates-ready", "general-updates-ready-hint", "general-updates-restart",
        "general-updates-unavailable", "general-updates-unavailable-source",
        "general-updates-unavailable-place", "general-updates-unavailable-failed",
        // The settings file: the row, the panels and the notices; the sheet before an
        // import; why a file cannot be used.
        "general-settings-file", "general-settings-file-hint", "general-settings-file-export",
        "general-settings-file-import", "general-settings-file-previous", "general-settings-file-previous-hint",
        "general-settings-file-restore", "general-settings-file-default-name", "general-settings-file-export-prompt",
        "general-settings-file-import-message", "general-settings-file-import-prompt",
        "general-settings-file-exported", "general-settings-file-imported",
        "general-settings-import-title", "general-settings-import-source", "general-settings-import-source-version",
        "general-settings-import-source-plain", "general-settings-import-scrolling", "general-settings-import-thumb-wheel",
        "general-settings-import-actions-none", "general-settings-import-actions-other",
        "general-settings-import-gestures", "general-settings-import-logitech", "general-settings-import-precise-pointer",
        "general-settings-import-desktops",
        "general-settings-import-apps-none", "general-settings-import-apps-other",
        "general-settings-import-apps-limit", "general-settings-import-menu-bar-on", "general-settings-import-menu-bar-off",
        "general-settings-import-launch-other", "general-settings-import-launch-hint",
        "general-settings-import-launch-app", "general-settings-import-launch-file", "general-settings-import-launch-script",
        "general-settings-import-launch-arguments", "general-settings-import-launch-identifier",
        "general-settings-import-launch-address", "general-settings-import-launch-shortcut",
        "general-settings-import-launch-any-other",
        "general-settings-import-action-address", "general-settings-import-action-shortcut",
        "general-settings-import-note",
        "general-settings-import-unreadable-other",
        "general-settings-import-kept-other",
        "general-settings-import-corrected-other",
        "general-settings-import-actions-title", "general-settings-import-action-line",
        "general-settings-import-action-line-app", "general-settings-import-action-open", "general-settings-import-action-named",
        "general-settings-import-action-unknown",
        "general-settings-import-gesture-line",
        "general-settings-import-confirm", "general-settings-import-cancel", "general-settings-import-ok",
        "general-settings-problem-import-title", "general-settings-problem-export-title",
        "general-settings-problem-unchanged", "general-settings-problem-read", "general-settings-problem-too-large",
        "general-settings-problem-not-settings", "general-settings-problem-newer", "general-settings-problem-damaged",
        "general-settings-problem-empty", "general-settings-problem-write", "general-settings-problem-backup",
        "general-settings-problem-store",
        "general-settings-problem-not-imported-title", "general-settings-problem-too-many",
        "general-settings-problem-not-stored",
        // The row under the card: whether Scrollio works, and its button.
        "general-status-on", "general-pause",
        // "Restore…": the last item under the kept settings.
        "general-settings-file-show-in-finder",
        // "Settings from Logi Options+": the row, its sheet and what the sheet lists.
        "general-options-plus", "general-options-plus-hint", "general-options-plus-title", "general-options-plus-source",
        "general-options-plus-mouse", "general-options-plus-name-app-expose", "general-options-plus-name-look-up", "general-options-plus-item", "general-options-plus-launch-hint", "general-options-plus-note",
        "general-options-plus-instead", "general-options-plus-gestures-button", "general-options-plus-gestures-app",
        "general-options-plus-invert-off",
        "general-options-plus-not-managed", "general-options-plus-running", "general-options-plus-left-out",
        "general-options-plus-left-out-app", "general-options-plus-left-out-gesture", "general-options-plus-left-out-missing-app",
        "general-options-plus-left-out-unknown-app", "general-options-plus-left-out-ring",
        "general-options-plus-left-out-pointer-speed", "general-options-plus-left-out-smart-action",
        "general-options-plus-note-rings", "general-options-plus-source-rings", "general-options-plus-rings", "general-options-plus-ring-count",
        "general-options-plus-ring-default", "general-options-plus-ring-same", "general-options-plus-ring-another",
        "general-options-plus-left-out-folder", "general-options-plus-left-out-steps", "general-options-plus-left-out-plugin",
        "general-options-plus-left-out-ring-app", "general-options-plus-left-out-ring-unreadable", "general-options-plus-left-out-ring-second",
        "general-options-plus-left-out-ring-more", "general-options-plus-left-out-ring-names", "general-options-plus-left-out-target",
        "general-options-plus-left-out-folder-plain", "general-options-plus-left-out-steps-plain", "general-options-plus-left-out-plugin-plain",
        "general-options-plus-left-out-unknown", "general-options-plus-launch-hint-rings", "general-options-plus-no-trigger",
        "general-options-plus-left-out-no-counterpart", "general-options-plus-left-out-ring-stock", "general-options-plus-ring-in-use",
        "general-options-plus-ring-place", "general-settings-import-launch-open", "general-settings-import-launch-open-any",
        "general-options-plus-problem-title", "general-options-plus-problem-read", "general-options-plus-problem-format",
        "general-options-plus-problem-nothing",
    ]

    /// The window and the kit: the sidebar, the + and − under a list.
    static let windowKeys = [
        "preferences-sidebar", "preferences-back", "list-add", "list-remove",
    ]

    /// Main menu and status-bar menu, the windows they open, and the toasts of the app.
    static let menuKeys = [
        "status-menu-pause", "status-menu-resume", "status-menu-allow-access", "status-menu-test-toasts",
        "status-menu-battery", "status-menu-battery-charging", "status-item-paused", "status-item-needs-access",
        "status-item-could-not-start", "status-menu-app-smoothing", "status-item-battery-low",
        "status-menu-title-paused", "status-menu-title-needs-access", "status-menu-title-could-not-start",
        "status-menu-try-again",
        "status-menu-title-cannot-post-events", "status-item-cannot-post-events",
        "status-menu-title-no-display-frames", "status-item-no-display-frames",
        "status-menu-open-accessibility-settings",
        // macOS 27.3: the permission is "System & App Protection Override"
        "status-menu-allow-access-override", "status-item-needs-access-override",
        "status-menu-title-needs-access-override", "status-menu-open-accessibility-settings-override",
        "toast-accessibility-lost-override",
        "status-item-accessibility", "status-item-accessibility-battery", "status-item-accessibility-battery-low",
        "scroll-monitor-title", "logitech-diagnostics-title",
        "toast-accessibility-lost", "toast-battery-low", "toast-battery-low-plain",
        "toast-battery-critical", "toast-battery-critical-plain",
        "logi_ble_hidpp_unstable_toast", "logi_ble_contention_standard_mouse_alias_toast",
        "logi-toast-a-button", "logi-toast-a-button-start", "logi-feature-pointer-speed", "logi-feature-haptics",
        "logi-feature-wheel-force", "logi-feature-press-force",
        "logi_hidpp_contention_toast", "openTargetScriptNotExecutable",
        "openTargetScriptExitedWithError", "toast-mos-quit", "toast-system-shortcut-off",
        "toast-open-address-failed", "toast-open-address-no-app", "toast-shortcut-not-found",
        "toast-shortcut-failed", "toast-shortcut-could-not-start",
        "launch-location-title", "launch-location-message", "launch-location-quit", "launch-location-continue",
        "main-menu-application", "main-menu-about", "main-menu-settings", "main-menu-services",
        "main-menu-hide", "main-menu-hide-others", "main-menu-show-all", "main-menu-quit",
        "main-menu-edit", "main-menu-undo", "main-menu-redo", "main-menu-cut", "main-menu-copy",
        "main-menu-paste", "main-menu-select-all", "main-menu-window", "main-menu-minimize",
        "main-menu-zoom", "main-menu-close", "main-menu-bring-all-to-front", "main-menu-help",
        "main-menu-welcome-guide", "main-menu-check-for-updates", "status-menu-update-waiting",
        "status-menu-update-ready",
        // Round 3 C4
        "status-menu-app-settings",
        // Round 4 D5: "Pause For" with its lengths, and a pause that says until when
        "status-menu-pause-for", "status-menu-pause-15-minutes", "status-menu-pause-1-hour",
        "status-menu-title-paused-until", "status-item-paused-until",
        // Round 4 D3
        "main-menu-view", "main-menu-back", "main-menu-forward", "scrolling-tab-title", "buttons-tab-title", "apps-tab-title", "general-tab-title",
    ]

    /// The Welcome Guide (Introduction window): its bar, the steps and their pictures.
    static let introKeys = [
        "intro-title", "intro-continue-button", "intro-back-button", "intro-step-of",
        "intro-welcome-picture", "intro-feature-scrolling", "intro-feature-scrolling-detail",
        "intro-feature-buttons", "intro-feature-buttons-detail", "intro-feature-gestures",
        "intro-feature-gestures-detail",
        "intro-access-title", "intro-access-text", "intro-access-waiting", "intro-access-waiting-detail",
        "intro-access-starting", "intro-access-paused", "intro-access-picture", "intro-status-granted",
        "intro-status-granted-detail", "intro-status-granted-detail-hidden-icon",
        "intro-open-settings-button", "intro-help-link", "intro-help-heading", "intro-help-text",
        "intro-help-finder-button",
        "intro-feel-title", "intro-feel-text", "intro-feel-text-watch", "intro-feel-text-still", "intro-feel-try",
        "intro-feel-trackpad", "intro-feel-not-running", "intro-feel-not-in-list", "intro-feel-smoothing-off",
        "intro-feel-try-area", "intro-feel-custom-hint", "intro-feel-caption-direct", "intro-feel-caption-quick",
        "intro-feel-caption-smooth", "intro-feel-caption-glide", "intro-feel-caption-float",
        "intro-access-could-not-start", "intro-access-could-not-start-title", "intro-access-todo",
        "intro-access-todo-detail", "intro-status-running",
        // macOS 27.3: System & App Protection Override, and an access for some apps only
        "intro-access-title-override", "intro-access-text-override", "intro-access-todo-detail-override",
        "intro-access-todo-some-apps", "intro-access-todo-detail-some-apps", "intro-access-waiting-override",
        "intro-access-waiting-detail-override", "intro-access-picture-override", "intro-open-settings-button-override",
        "intro-status-granted-override", "intro-help-text-override",
        "intro-access-cannot-post-events-title", "intro-feel-cannot-post-events",
        "intro-access-no-display-frames-title", "intro-feel-no-display-frames",
        "intro-access-cannot-listen-title", "intro-access-cannot-listen", "intro-open-input-monitoring",
        "intro-options-plus-title", "intro-options-plus-text", "intro-options-plus-text-done", "intro-options-plus-done",
        "intro-options-plus-done-detail", "intro-options-plus-picture",
        "intro-options-plus-text-rings", "intro-options-plus-text-done-rings", "intro-options-plus-picture-rings",
        "intro-options-plus-rings-more", "intro-options-plus-picture-more",
        "intro-finish-title", "intro-finish-text", "intro-finish-picture", "intro-finish-picture-hidden-icon",
        "intro-finish-hidden-icon-paused", "intro-finish-title-hidden-icon-paused",
        "intro-done-button",
        "intro-finish-next-buttons", "intro-finish-next-gestures", "intro-finish-next-ring",
    ]

    /// The Shortcut Ring: its action, its pane and its lines elsewhere.
    static let ringKeys = [
        "shortcutRing", "ring-menu-tooltip", "ring-tab-title",
        "ring-trigger", "ring-trigger-none", "ring-trigger-none-short", "ring-trigger-bound", "ring-trigger-choice-record", "ring-undo-choose-trigger", "ring-trigger-apps",
        "ring-trigger-set-up", "ring-freeze-pointer", "ring-freeze-pointer-hint",
        "ring-trigger-one", "ring-trigger-one-key", "ring-trigger-click-way", "ring-trigger-named",
        "ring-place-top", "ring-place-top-right", "ring-place-right", "ring-place-bottom-right",
        "ring-place-bottom", "ring-place-bottom-left", "ring-place-left", "ring-place-top-left",
        "ring-action-none", "ring-preview-description", "buttons-note-shortcut-ring",
        "ring-recorder-waiting", "ring-recorder-refused",
        "general-settings-import-ring", "general-settings-import-ring-line", "general-settings-import-ring-trigger",
        "general-settings-import-ring-line-app", "general-settings-import-ring-trigger-app",
        "general-settings-import-app-rings-other",
        "general-settings-import-app-buttons-other",
        "general-settings-import-app-gestures-other",
        "general-settings-import-gesture-line-app", "general-settings-import-launch-trigger-app",
        "general-settings-import-gesture-defaults-app", "general-settings-import-gesture-invert-app",
        "general-settings-import-gesture-line-button", "general-settings-import-gesture-defaults-button",
        "ring-undo-reset",
        "ring-panel-label-app",
        // Round 4 D6: the drawing as an editor ("Swap With", "Clear", "Undo Swap")
        "ring-color", "ring-color-none", "ring-color-each", "ring-color-other", "ring-color-blue",
        "ring-color-purple", "ring-color-pink", "ring-color-red", "ring-color-orange", "ring-color-yellow",
        "ring-color-green", "ring-color-teal", "ring-card-tip", "ring-card-shared", "ring-editor-action",
        "ring-editor-opens", "ring-editor-address", "ring-editor-runs", "ring-editor-choose", "ring-editor-empty",
        "ring-place-add", "ring-undo-color",
        "ring-menu-swap-with", "ring-menu-swap-item", "ring-menu-clear", "ring-undo-swap",
        "ring-menu-place-top", "ring-menu-place-top-right", "ring-menu-place-right", "ring-menu-place-bottom-right",
        "ring-menu-place-bottom", "ring-menu-place-bottom-left", "ring-menu-place-left", "ring-menu-place-top-left",
    ]

    static let keys = mouseKeys + scrollingKeys + buttonsKeys + gesturesKeys + ringKeys + appsKeys
        + generalKeys + windowKeys + menuKeys + introKeys

    // MARK: - Formatted strings

    /// What each `String(format:)` call site passes, in order: "@" a String, "d" an Int.
    /// Every catalog value that code formats is here (outside the Logitech internals and
    /// the toast debug menu); a value must take exactly these arguments, or the text shows
    /// garbage or crashes. Add the key with its arguments when you format a new string.
    static let formatArguments: [String: String] = [
        // The recorder's popover: the icon well, and a typed character in the chooser
        "key-recorder-icon-use-character": "@",
        // "Keypad 5"
        "key-name-keypad": "@",
        // The app that takes a mouse button before the recorder
        "key-recorder-button-taken-by": "@",
        // Mouse pane
        "mouse-header-connected-several": "@",
        "mouse-battery-about": "@",
        "mouse-battery-not-charging": "@",
        "mouse-battery-accessibility": "@",
        "mouse-battery-accessibility-charging": "@",
        "mouse-pointer-speed-value": "d",
        "mouse-macos-tracking-speed-value": "dd",
        "mouse-wheel-readback-one": "@",
        "mouse-readback-sending": "@",
        "mouse-readback-refused": "@@",
        "mouse-readback-no-answer": "@",
        "mouse-readback-not-kept": "@",
        "mouse-readback-changed": "@",
        "logi-other-app-running": "@",
        "logi-other-apps-running": "@",
        "logi-other-app-takes-button": "@",
        // Scrolling pane
        "scrolling-key-clear-for": "@",
        "scrolling-speed-value": "@",
        // Buttons pane (ButtonTriggerNaming also names the Scrolling pane's hold keys)
        "buttons-trigger-placed": "@d",
        "buttons-trigger-press-kind": "@@",
        "buttons-trigger-number": "d",
        "buttons-trigger-logitech": "@",
        "buttons-trigger-logitech-twin": "@",
        "buttons-trigger-key": "d",
        "buttons-header-count": "d",
        "buttons-header-answer": "@",
        "buttons-note-standard-button": "@",
        "buttons-note-standard-button-no-pulse": "@",
        "buttons-place-used-by": "d",
        // Gestures pane
        "gestures-gesture-button-bound": "@",
        // The line under "Up and Down follow the hand too" (what opens with the hand: one
        // name, or a list), and the sentence a row shows in place of its action
        "gesture-follow-actions-hint-one": "@",
        "gesture-follow-actions-hint-several": "@",
        "gesture-follow-action-value": "@",
        // Apps pane
        "apps-detail-inherit-on": "@",
        "apps-detail-inherit-off": "@",
        "apps-detail-ring-general-on": "@",
        "apps-detail-ring-general-off": "@",
        "apps-detail-gestures-general-on": "@",
        "apps-detail-gestures-general-off": "@",
        "apps-trigger-everywhere": "@",
        "apps-trigger-only-here": "@@",
        "apps-trigger-mixed": "@@@",
        "apps-trigger-none": "@",
        "apps-summary-own": "@",
        "apps-summary-buttons-other": "d",
        "apps-trigger-only-in": "@@",
        "apps-trigger-own-ring": "@",
        "apps-trigger-own-rings": "@",
        "apps-trigger-own-gestures": "@",
        "apps-trigger-own-gestures-each": "@",
        "apps-detail-ring-suggested-empty-on-purpose-other": "d",
        "apps-trigger-only-in-each": "@",
        "apps-trigger-app-with": "@@",
        "apps-buttons-note-thumb-wheel": "@",
        "apps-undo-remove-buttons": "@",
        "apps-undo-copy-gestures": "@",
        "apps-undo-copy-ring": "@",
        "apps-undo-use-suggested": "@",
        "apps-undo-copy-scrolling": "@",
        "apps-ring-layout-empty-other": "d",
        "apps-ring-layout-would-empty-other": "d",
        // General pane
        "about-version": "@@",
        "about-version-commit": "@@@",
        "about-version-commit-date": "@@@@",
        "general-updates-last-checked": "@",
        "general-updates-waiting": "@",
        "general-updates-ready": "@",
        "general-settings-file-previous-hint": "d@",
        "general-settings-file-default-name": "@",
        "general-settings-file-exported": "@",
        "general-settings-import-source": "@@@",
        "general-settings-import-source-version": "@@",
        "general-settings-import-source-plain": "@",
        "general-settings-import-actions-other": "d",
        "general-settings-import-apps-other": "d",
        "general-settings-import-launch-other": "d",
        "general-settings-import-launch-app": "@@",
        "general-settings-import-launch-file": "@@",
        "general-settings-import-launch-script": "@@",
        "general-settings-import-launch-arguments": "@@",
        "general-settings-import-launch-identifier": "@@",
        "general-settings-import-launch-address": "@@",
        "general-settings-import-launch-shortcut": "@@",
        "general-settings-import-launch-any-other": "d",
        "general-settings-import-action-address": "@",
        "general-settings-import-action-shortcut": "@",
        "general-settings-import-unreadable-other": "d",
        "general-settings-import-kept-other": "d",
        "general-settings-import-corrected-other": "d",
        "general-settings-import-action-line": "@@",
        "general-settings-import-action-line-app": "@@@",
        "general-settings-import-action-open": "@",
        "general-settings-import-action-named": "@@",
        "general-settings-import-gesture-line": "@@",
        "general-settings-import-ring-line": "@@",
        "general-settings-import-ring-trigger": "@",
        "general-settings-import-ring-line-app": "@@@",
        "general-settings-import-ring-trigger-app": "@@",
        "general-settings-import-app-rings-other": "d",
        "general-settings-import-app-buttons-other": "d",
        "general-settings-import-app-gestures-other": "d",
        "general-settings-import-gesture-line-app": "@@@",
        "general-settings-import-launch-trigger-app": "@@",
        "general-settings-import-gesture-defaults-app": "@",
        "general-settings-import-gesture-invert-app": "@",
        "general-settings-import-gesture-line-button": "@@@",
        "general-settings-import-gesture-defaults-button": "@",
        "general-settings-import-precise-pointer": "@",
        "general-settings-import-desktops": "@",
        "general-options-plus-source": "@",
        "general-options-plus-item": "@@",
        "general-options-plus-instead": "@@",
        "general-options-plus-gestures-button": "@",
        "general-options-plus-gestures-app": "@",
        "general-options-plus-left-out-app": "@@@",
        "general-options-plus-left-out-gesture": "@@",
        "general-options-plus-left-out-missing-app": "@",
        "general-options-plus-left-out-unknown-app": "@",
        "general-options-plus-ring-count": "d", "general-options-plus-left-out-folder": "@", "general-options-plus-left-out-steps": "@",
        "general-options-plus-left-out-plugin": "@", "general-options-plus-left-out-ring-app": "@",
        "general-options-plus-left-out-ring-unreadable": "@", "intro-options-plus-picture-rings": "@", "intro-options-plus-rings-more": "d",
        "intro-options-plus-picture-more": "d", "general-options-plus-left-out-no-counterpart": "@", "general-options-plus-ring-place": "@@",
        "general-settings-import-launch-open": "d", "general-settings-import-launch-open-any": "d",
        "general-options-plus-left-out-ring-second": "@", "general-options-plus-left-out-ring-more": "@",
        "general-options-plus-left-out-ring-names": "@", "general-options-plus-left-out-target": "@",
        // An app's page
        "apps-buttons-note": "@",
        "apps-buttons-note-empty": "@",
        "apps-buttons-everywhere": "@",
        "apps-buttons-everywhere-own-gestures": "@",
        "apps-buttons-add-general-item": "@@",
        // The trigger pull-down of the Gestures and Shortcut Ring panes
        "buttons-trigger-choice-item": "@@",
        "buttons-trigger-choice-replaced": "@",
        "ring-trigger-bound": "@",
        "ring-trigger-apps": "@",
        "ring-trigger-named": "@",
        // A button's own gestures
        "gestures-trigger-choice-own": "@",
        "gestures-own-one": "@",
        "gestures-own-several": "@",
        "gestures-own-title": "@",
        "gestures-own-title-app": "@@",
        "gestures-own-shared": "@",
        "gestures-own-shared-on": "@",
        "gestures-own-place-app": "@@",
        "gestures-own-note": "@",
        "general-settings-problem-damaged": "@",
        "general-settings-problem-too-many": "d",
        // Welcome Guide
        "intro-step-of": "dd",
        // Status-bar menu and toasts
        "status-menu-battery": "@@",
        "status-menu-battery-charging": "@@",
        "status-menu-app-smoothing": "@",
        "status-menu-update-waiting": "@",
        "status-menu-update-ready": "@",
        // Round 4 D5: the time a pause ends at
        "status-menu-title-paused-until": "@",
        "status-item-paused-until": "@",
        "status-item-accessibility-battery": "@",
        "toast-battery-low": "@@",
        "toast-battery-low-plain": "@",
        "toast-battery-critical": "@@",
        "toast-battery-critical-plain": "@",
        "logi_ble_hidpp_unstable_toast": "@",
        "logi_ble_contention_standard_mouse_alias_toast": "@",
        "logi_hidpp_contention_toast": "@",
        "openTargetFileNotFound": "@",
        "openTargetFileFailed": "@",
        "openTargetAppNotFound": "@",
        "openTargetAppLaunchFailed": "@",
        "openTargetScriptNotFound": "@",
        "openTargetScriptNotExecutable": "@",
        "openTargetScriptFailed": "@",
        "openTargetScriptExitedWithError": "@d",
        "toast-system-shortcut-off": "@",
        "open-target-address-opens": "@",
        "toast-open-address-failed": "@",
        "toast-open-address-no-app": "@",
        "toast-shortcut-not-found": "@",
        "toast-shortcut-failed": "@",
        "toast-shortcut-could-not-start": "@",
        // Round 2 B1: "Scrolling in Safari", the line under the app's box, the thumb wheel's
        "apps-detail-scrolling-choice": "@",
        "apps-detail-scrolling-macos-hint": "@",
        "apps-undo-scrolling-choice": "@",
        "apps-undo-ring-switch": "@",
        "buttons-edit-row": "@",
        "apps-detail-allowlist-note": "@",
        "apps-detail-thumb-wheel-shared": "@",
        "buttons-default-with": "@",
        "apps-buttons-same-as-other-apps": "@",
        "buttons-trigger-choice-recorded-replaces": "@",
        "ring-panel-label-app": "@",
        "buttons-default-runs-another": "@",
        // Round 3 C1: "Show in Safari › Gestures"
        "buttons-show-in-app-part": "@@",
        // Round 3 C4: "Settings for Safari…" and the line that offers to add Safari
        "status-menu-app-settings": "@",
        "apps-not-on-list": "@",
        "apps-add-named": "@",
        // Round 4 D4: "Different in Safari and Figma", "3 more"
        "apps-different-in": "@",
        "apps-different-more": "d",
        // Round 4 D6: "Top Right (Copy)" in a place's "Swap With"
        "ring-menu-swap-item": "@@",
    ]

    /// The arguments `format` reads, in argument order: "%2$d of %1$@" -> "@d"; "@" an
    /// object, "d" an integer, "f" a floating-point number, "s" a C string, "p" a pointer.
    /// Nil when they cannot be told: a position left out, or read as two types.
    static func arguments(ofFormat format: String) -> String? {
        let pattern = "%(?:(\\d+)\\$)?[-+ #0']*(?:\\d+|\\*)?(?:\\.(?:\\d+|\\*))?(?:hh|h|ll|l|q|L|z|t|j)?([@dDiuUxXoOcCfFeEgGaAsSp%])"
        let regex = try! NSRegularExpression(pattern: pattern)
        let text = format as NSString
        var next = 1
        var types: [Int: Character] = [:]
        for match in regex.matches(in: format, range: NSRange(location: 0, length: text.length)) {
            let conversion = text.substring(with: match.range(at: 2))
            if conversion == "%" { continue }
            let position: Int
            if match.range(at: 1).location != NSNotFound {
                position = Int(text.substring(with: match.range(at: 1))) ?? 0
            } else {
                position = next
                next += 1
            }
            let type: Character
            switch conversion {
            case "@": type = "@"
            case "f", "F", "e", "E", "g", "G", "a", "A": type = "f"
            case "s", "S": type = "s"
            case "p": type = "p"
            default: type = "d"
            }
            if let seen = types[position], seen != type { return nil }
            types[position] = type
        }
        let positions = types.keys.sorted()
        guard positions == (0..<positions.count).map({ $0 + 1 }) else { return nil }
        return String(positions.map { types[$0]! })
    }

    private static let missing = "\u{1}missing"

    /// A test that reads the app's English text: not for a run in another language (the test
    /// plan `DebugInLanguage`).
    private static func needsEnglish() throws {
        let language = Bundle.main.preferredLocalizations.first ?? "?"
        try XCTSkipUnless(language == "en", "reads English; the app is in \(language)")
    }

    private func bundle(for locale: String) -> Bundle? {
        let app = Bundle(for: PreferencesSplitViewController.self)
        guard let path = app.path(forResource: locale, ofType: "lproj") else { return nil }
        return Bundle(path: path)
    }

    /// A key that is in no array is checked by nobody: about 25 were not (the ring's "Freeze
    /// pointer" row, "Set Up…", the two switches under trackpad-style, eight of the "Open
    /// App or File…" popover, the Logitech toasts' words). So the rule of AGENTS.md is read
    /// from the catalog: every key written as an identifier (lower-case words joined by
    /// hyphens) is in the array of its area. The names of the recorder's icons are left to
    /// `ShortcutIconChooserTests.testEverySymbolIsReadByAName`.
    func testEveryKeyOfTheCatalogWrittenAsAnIdentifierIsListed() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("Scrollio/Localizable.xcstrings"))
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: Any])
        XCTAssertGreaterThan(strings.count, 900, "the catalog was read")
        let identifier = try NSRegularExpression(pattern: "^[a-z]+(-[a-z0-9]+)+$")
        let listed = Set(Self.keys)
        let unlisted = strings.keys.filter { key in
            identifier.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)) != nil
                && !key.hasPrefix("key-recorder-icon-name-") && !listed.contains(key)
        }
        XCTAssertEqual(unlisted.sorted(), [], "add each to the array of its area")
    }

    /// A key belongs to one area, so two tasks never list the same key.
    func testEveryKeyIsListedOnce() {
        var seen = Set<String>()
        let repeated = Self.keys.filter { !seen.insert($0).inserted }
        XCTAssertEqual(repeated, [])
    }

    /// What the app answers for a listed key is a text, in every language it has.
    func testEveryLocaleTranslatesThePreferencesStrings() throws {
        for locale in Self.locales {
            guard let localized = bundle(for: locale) else {
                XCTFail("\(locale).lproj is missing")
                continue
            }
            // (What only the debug build shows is English alone.)
            for key in Self.keys where locale == "en" || StringCatalog.localizable?.strings[key]?.isTranslated == true {
                let value = localized.localizedString(forKey: key, value: Self.missing, table: nil)
                XCTAssertNotEqual(value, Self.missing, "\(locale): \(key) missing")
                XCTAssertNotEqual(value, key, "\(locale): \(key) shows the raw key")
                XCTAssertFalse(value.isEmpty, "\(locale): \(key) empty")
            }
        }
    }

    /// The project offers the languages of the table, no more and no fewer.
    func testTheProjectHasEveryLanguage() throws {
        let project = try String(contentsOf: StringCatalog.root.appendingPathComponent("Scrollio.xcodeproj/project.pbxproj"), encoding: .utf8)
        let list = try XCTUnwrap(project.range(of: #"knownRegions = \(([^)]*)\)"#, options: .regularExpression))
        let regions = project[list].components(separatedBy: "(")[1].components(separatedBy: CharacterSet(charactersIn: ",\n\t\" )"))
        XCTAssertEqual(Set(regions).subtracting([""]), Set(Self.languages.keys).union(["en", "Base"]))
    }

    /// `scripts/localize.py`, which hands the texts out and takes them back, has the same
    /// languages with the same plural forms.
    func testTheScriptHasTheSameLanguages() throws {
        let script = try String(contentsOf: StringCatalog.root.appendingPathComponent("scripts/localize.py"), encoding: .utf8)
        let line = try NSRegularExpression(pattern: #"^    "([A-Za-z-]+)": Language\("[^"]+", \(([^)]*)\)"#, options: .anchorsMatchLines)
        var found: [String: Set<String>] = [:]
        for match in line.matches(in: script, range: NSRange(script.startIndex..., in: script)) {
            let text = script as NSString
            let forms = text.substring(with: match.range(at: 2)).components(separatedBy: CharacterSet(charactersIn: ", \""))
            found[text.substring(with: match.range(at: 1))] = Set(forms).subtracting([""])
        }
        XCTAssertEqual(found, Self.languages)
    }

    /// A translated language has every string of both catalogs, with the plural forms it
    /// needs, not empty, not the key, and with the spaces at its ends that English has.
    func testEveryLanguageHasEveryString() throws {
        for (name, catalog) in try StringCatalog.both() {
            for (key, entry) in catalog.translated {
                let english = try XCTUnwrap(entry.texts["en"], key)
                for language in Self.locales {
                    guard let texts = entry.texts[language] else {
                        XCTFail("\(name), \(language): \(key) is not translated")
                        continue
                    }
                    let forms = language == "en" ? ["one", "other"] : try XCTUnwrap(Self.languages[language])
                    XCTAssertEqual(Set(texts.keys), english.count > 1 ? forms : [""], "\(name), \(language): the plural forms of \(key)")
                    for (form, text) in texts {
                        let label = "\(name), \(language): \(key) \(form)"
                        XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(label) is empty")
                        XCTAssertFalse(text == key && !(english[""] == key), "\(label) shows the raw key")
                        let source = english[form] ?? english["other"] ?? english[""] ?? ""
                        XCTAssertEqual(Self.edges(of: text), Self.edges(of: source), "\(label): the spaces at the ends of \"\(text)\"")
                    }
                }
            }
        }
    }

    private static func edges(of text: String) -> [Int] {
        return [text.prefix { $0.isWhitespace }.count, text.reversed().prefix { $0.isWhitespace }.count]
    }

    /// What the catalog says is what the app shows: every translation is in the build.
    func testEveryTranslationIsInTheApp() throws {
        for (name, catalog) in try StringCatalog.both() {
            for language in Self.locales where language != "en" {
                let localized = try XCTUnwrap(bundle(for: language), "\(language).lproj")
                for (key, entry) in catalog.translated {
                    guard let text = entry.texts[language]?[""] else { continue }
                    XCTAssertEqual(localized.localizedString(forKey: key, value: Self.missing, table: name), text, "\(language): \(key)")
                }
            }
        }
    }

    /// In every language, a formatted string takes what its call site passes: as many
    /// arguments, of the same types, in the same order, in each of its plural forms.
    func testEveryFormattedStringTakesWhatItsCallSitePasses() throws {
        let catalog = try XCTUnwrap(StringCatalog.localizable)
        for (key, entry) in catalog.translated {
            let english = try XCTUnwrap(entry.texts["en"]?["other"] ?? entry.texts["en"]?[""], key)
            let passed = Self.formatArguments[key] ?? Self.arguments(ofFormat: english)
            for language in Self.locales {
                for (form, text) in entry.texts[language] ?? [:] {
                    XCTAssertEqual(Self.arguments(ofFormat: text), passed, "\(language): \(key) \(form) = \"\(text)\"")
                }
            }
        }
        XCTAssertEqual(Self.formatArguments.keys.filter { catalog.strings[$0] == nil }, [])
    }

    /// The signs and names that no language changes are in the translation as often as in
    /// English: the modifier keys, the arrow of a path, line breaks; and Scrollio's name.
    func testEveryLanguageKeepsTheSignsAndTheName() throws {
        for (name, catalog) in try StringCatalog.both() {
            for (key, entry) in catalog.translated {
                let english = entry.texts["en"]?["other"] ?? entry.texts["en"]?[""] ?? ""
                for language in Self.locales where language != "en" {
                    for text in (entry.texts[language] ?? [:]).values {
                        for sign in "⌘⌥⌃⇧›\n" {
                            XCTAssertEqual(
                                text.filter { $0 == sign }.count, english.filter { $0 == sign }.count,
                                "\(name), \(language): \(sign.debugDescription) in \(key) = \"\(text)\""
                            )
                        }
                        for kept in ["Scrollio", "SmartShift", "Logi Options+", "HID++"] where english.contains(kept) {
                            XCTAssertTrue(text.contains(kept), "\(name), \(language): \(kept) in \(key) = \"\(text)\"")
                        }
                    }
                }
            }
        }
    }

    /// The names of the places in Settings.
    private static let places = [
        "general-tab-title", "scrolling-tab-title", "buttons-tab-title", "gestures-tab-title", "ring-tab-title",
        "mouse-tab-title", "apps-tab-title",
    ]

    /// A sentence that sends the reader to a place of Settings calls it as the sidebar does,
    /// in every language ("Set the directions under Gestures.", "Show in Buttons", "…
    /// Scrolling › While you hold a key"). English is read for where a place is named:
    /// after "under", "in", "from", "as", "to" or an arrow, or before an arrow.
    func testSentencesCallThePlacesOfSettingsAsTheSidebarDoes() throws {
        let catalog = try XCTUnwrap(StringCatalog.localizable)
        var named = 0
        for place in Self.places {
            let english = try XCTUnwrap(catalog.strings[place]?.texts["en"]?[""])
            let word = NSRegularExpression.escapedPattern(for: english)
            let mention = try NSRegularExpression(
                pattern: "(?:\\b[Uu]nder|\\b[Ii]n|\\b[Ff]rom|\\b[Aa]s|\\bto|›) (?:the )?\(word)\\b(?! in\\b)(?!-)|\\b\(word) ›"
            )
            for (key, entry) in catalog.translated {
                let text = (entry.texts["en"]?["other"] ?? entry.texts["en"]?[""] ?? "")
                    // (A path in System Settings has macOS's names.)
                    .replacingOccurrences(of: "System Settings › \(english)", with: "")
                guard mention.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil else { continue }
                named += 1
                for language in Self.locales where language != "en" {
                    let name = try XCTUnwrap(catalog.strings[place]?.texts[language]?[""], "\(language): \(place)")
                    for translation in (entry.texts[language] ?? [:]).values {
                        XCTAssertTrue(
                            translation.localizedCaseInsensitiveContains(name),
                            "\(language): \(key) = \"\(translation)\" does not call the place \"\(name)\""
                        )
                    }
                }
            }
        }
        XCTAssertGreaterThan(named, 35, "the sentences were found")
    }

    /// The catalogs are written one way (AGENTS.md, "Strings"), so that a change of one text
    /// is a change of one line, whatever wrote it.
    func testTheCatalogsAreWrittenTheirOneWay() throws {
        let localizable = try XCTUnwrap(StringCatalog.localizable), main = try XCTUnwrap(StringCatalog.main)
        XCTAssertTrue(localizable.text == StringCatalog.written(localizable.text, colon: ": ") + "\n", "Localizable.xcstrings: scripts/localize.py says how")
        XCTAssertTrue(main.text == StringCatalog.written(main.text, colon: " : "), "Main.xcstrings: Xcode's own form")
    }

    /// A string a language does not have is shown in English, a count in English too, and
    /// never as its key.
    func testAMissingTranslationIsShownInEnglish() throws {
        try Self.needsEnglish()
        let folder = TestDefaults.makeStore(for: self).fileURL.deletingLastPathComponent().appendingPathComponent("Half.bundle")
        for (language, table) in [("en", ["a-key": "English", "b-key": "Only English"]), ("sl", ["a-key": "Slovensko"])] {
            let lproj = folder.appendingPathComponent("\(language).lproj")
            try FileManager.default.createDirectory(at: lproj, withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: table, format: .xml, options: 0)
                .write(to: lproj.appendingPathComponent("Localizable.strings"))
        }
        let whole = try XCTUnwrap(Bundle(url: folder))
        let slovenian = try XCTUnwrap(whole.path(forResource: "sl", ofType: "lproj").flatMap(Bundle.init(path:)))
        XCTAssertEqual(LocalizedText.string(forKey: "a-key", in: slovenian, english: LocalizedText.english(of: whole)), "Slovensko")
        XCTAssertEqual(LocalizedText.string(forKey: "b-key", in: slovenian, english: LocalizedText.english(of: whole)), "Only English")
        XCTAssertEqual(LocalizedText.string(forKey: "c-key", in: slovenian, english: LocalizedText.english(of: whole)), "c-key")
        XCTAssertEqual(NSLocalizedString("general-tab-title", comment: ""), "General")
        XCTAssertEqual(NSLocalizedString("no-such-key", comment: ""), "no-such-key")
    }

    /// The English of a count: the number decides, in one call.
    func testACountIsWrittenByItsPluralForms() throws {
        try Self.needsEnglish()
        func text(_ key: String, _ count: Int) -> String {
            return String(format: NSLocalizedString(key, comment: ""), count)
        }
        XCTAssertEqual(text("buttons-header-count", 1), "1 button has an action")
        XCTAssertEqual(text("buttons-header-count", 2), "2 buttons have actions")
        XCTAssertEqual(text("general-settings-import-apps-other", 1), "1 app on the list")
        XCTAssertEqual(text("general-settings-import-apps-other", 21), "21 apps on the list")
        XCTAssertEqual(text("apps-different-more", 3), "3 more")
        XCTAssertEqual(text("apps-ring-layout-empty-other", 1), "1 place stays empty: its keys can't be typed on this keyboard layout.")
        XCTAssertEqual(text("general-settings-import-launch-other", 1), "1 action opens an app or a file, or runs a script")
    }

    /// The form Foundation takes for a count, in the language the tests run in: the one the
    /// language's rules name (Slovenian has a form for two, Polish and Russian one for 2 to 4).
    func testACountTakesTheFormOfTheLanguage() throws {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let counts = [0, 1, 2, 3, 5, 21, 22, 101, 102]
        let forms: [String: [String]] = [
            "en": ["other", "one", "other", "other", "other", "other", "other", "other", "other"],
            "de": ["other", "one", "other", "other", "other", "other", "other", "other", "other"],
            "sl": ["other", "one", "two", "few", "other", "other", "other", "one", "two"],
            "pl": ["many", "one", "few", "few", "many", "many", "few", "many", "few"],
            "ru": ["many", "one", "few", "few", "many", "one", "few", "one", "few"],
            "ja": Array(repeating: "other", count: 9),
        ]
        guard let expected = forms[language] else { throw XCTSkip("no table for \(language)") }
        let texts = try XCTUnwrap(StringCatalog.localizable?.strings["buttons-header-count"]?.texts[language])
        for (count, form) in zip(counts, expected) {
            let text = try XCTUnwrap(texts[form], "\(language) has no form \(form)")
            XCTAssertEqual(
                String(format: NSLocalizedString("buttons-header-count", comment: ""), count),
                text.replacingOccurrences(of: "%d", with: "\(count)"),
                "\(language), \(count)"
            )
        }
    }

    /// Sentences follow one another with a space, but not after a full-width full stop.
    func testSentencesAreJoinedAsTheLanguageWritesThem() throws {
        try Self.needsEnglish()
        XCTAssertEqual(LocalizedText.joined(["One.", "Two."]), "One. Two.")
        XCTAssertEqual(LocalizedText.joined(["One.", ""]), "One.")
        XCTAssertEqual(LocalizedText.joined(["一。", "二。"]), "一。二。")
        XCTAssertEqual(LocalizedText.fullStop, ".")
    }

    /// The interface never says "pane" or "part" (AGENTS.md, "Words in the interface"): a
    /// place has its name. "The file is damaged: its part “…” cannot be read." did.
    func testNoStringSaysPaneOrPart() throws {
        let words = try NSRegularExpression(pattern: "\\b(pane|panes|part|parts)\\b", options: .caseInsensitive)
        let catalog = try XCTUnwrap(StringCatalog.localizable)
        for key in Self.keys {
            for value in (catalog.strings[key]?.texts["en"] ?? [:]).values {
                XCTAssertNil(words.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)), "\(key) = \"\(value)\"")
            }
        }
    }

    /// A listed string that reads arguments is formatted somewhere: its call site is in
    /// `formatArguments`, so the check above covers it.
    func testEveryListedStringWithArgumentsIsInTheTable() throws {
        let catalog = try XCTUnwrap(StringCatalog.localizable)
        for key in Self.keys {
            for value in (catalog.strings[key]?.texts["en"] ?? [:]).values {
                guard let arguments = Self.arguments(ofFormat: value), !arguments.isEmpty else { continue }
                XCTAssertNotNil(Self.formatArguments[key], "\(key) = \"\(value)\": add its call site's arguments to formatArguments")
            }
        }
    }

    /// What an app has of its own reads "Own: 1 button, thumb wheel, gestures and ring"
    /// (owner, Q24): a colon after "Own", the list as ListFormatter joins it, "ring" for the
    /// Shortcut Ring; "Nothing of its own yet" while it has nothing.
    func testAnAppsSummaryReadsOwnColonAndAList() throws {
        try Self.needsEnglish()
        let kinds = [String(format: NSLocalizedString("apps-summary-buttons-other", comment: ""), 1)]
            + ["apps-summary-thumb-wheel", "apps-summary-gestures", "apps-summary-ring"].map { NSLocalizedString($0, comment: "") }
        XCTAssertEqual(kinds, ["1 button", "thumb wheel", "gestures", "ring"])
        let list = ListFormatter.localizedString(byJoining: kinds)
        XCTAssertEqual(String(format: NSLocalizedString("apps-summary-own", comment: ""), list), "Own: " + list)
        XCTAssertEqual(NSLocalizedString("apps-summary-none", comment: ""), "Nothing of its own yet")
    }

    func testTheFormatReaderReadsWhatStringFormatReads() {
        XCTAssertEqual(Self.arguments(ofFormat: "No arguments"), "")
        XCTAssertEqual(Self.arguments(ofFormat: "100%% sure"), "")
        XCTAssertEqual(Self.arguments(ofFormat: "Button %d"), "d")
        XCTAssertEqual(Self.arguments(ofFormat: "%1$@ (button %2$d)"), "@d")
        XCTAssertEqual(Self.arguments(ofFormat: "%2$d is %1$@"), "@d", "positions, not the order in the text")
        XCTAssertEqual(Self.arguments(ofFormat: "%@ and %ld, %.2f"), "@df")
        XCTAssertEqual(Self.arguments(ofFormat: "%1$@ again %1$@"), "@", "one argument read twice")
        XCTAssertNil(Self.arguments(ofFormat: "%2$@ only"), "the first argument is left out")
        XCTAssertNil(Self.arguments(ofFormat: "%1$@ or %1$d"), "one argument read as two types")
        // A value that took one argument less than its call site passes fails the table check.
        XCTAssertNotEqual(Self.arguments(ofFormat: "Version %@"), Self.formatArguments["about-version"])
    }
}

/// A string catalog as it is in the sources, for the tests.
struct StringCatalog {

    struct Entry {
        /// It is for every language (what only the debug build shows is not).
        let isTranslated: Bool
        /// language → plural form ("" for a string without a count) → text
        let texts: [String: [String: String]]
    }

    let text: String
    let strings: [String: Entry]

    var translated: [(key: String, value: Entry)] {
        return strings.filter(\.value.isTranslated).sorted { $0.key < $1.key }
    }

    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    static let localizable = try? StringCatalog(path: "Scrollio/Localizable.xcstrings")
    static let main = try? StringCatalog(path: "Scrollio/mul.lproj/Main.xcstrings")

    static func both() throws -> [(name: String, catalog: StringCatalog)] {
        return [("Localizable", try XCTUnwrap(localizable)), ("Main", try XCTUnwrap(main))]
    }

    init(path: String) throws {
        text = try String(contentsOf: Self.root.appendingPathComponent(path), encoding: .utf8)
        let object = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        let entries = try XCTUnwrap(object?["strings"] as? [String: [String: Any]])
        strings = Dictionary(uniqueKeysWithValues: entries.map { key, entry in
            var texts: [String: [String: String]] = [:]
            for (language, value) in entry["localizations"] as? [String: [String: Any]] ?? [:] {
                func text(_ unit: Any?) -> String? {
                    return ((unit as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
                }
                if let plain = text(value) {
                    texts[language] = ["": plain]
                } else if let plural = (value["variations"] as? [String: Any])?["plural"] as? [String: Any] {
                    texts[language] = plural.compactMapValues(text)
                }
            }
            if texts["en"] == nil { texts["en"] = ["": key] }
            return (key, Entry(isTranslated: entry["shouldTranslate"] as? Bool ?? true, texts: texts))
        })
    }

    /// JSON `text` with two spaces for each level and `colon` after a name; what is inside
    /// the quotation marks and the order stay.
    static func written(_ text: String, colon: String) -> String {
        var out = "", depth = 0, isInString = false, isEscaped = false
        func newLine() { out += "\n" + String(repeating: "  ", count: depth) }
        var isEmpty = false
        for character in text.unicodeScalars {
            if isInString {
                out.unicodeScalars.append(character)
                if isEscaped { isEscaped = false } else if character == "\\" { isEscaped = true } else if character == "\"" { isInString = false }
                continue
            }
            switch character {
            case " ", "\n", "\t", "\r": continue
            case "{", "[":
                if isEmpty { newLine() }
                out.unicodeScalars.append(character)
                depth += 1
                isEmpty = true
                continue
            case "}", "]":
                depth -= 1
                if !isEmpty { newLine() }
                out.unicodeScalars.append(character)
            case ",":
                out += ","
                newLine()
            case ":":
                out += colon
            default:
                if isEmpty { newLine() }
                out.unicodeScalars.append(character)
                isInString = character == "\""
            }
            isEmpty = false
        }
        return out
    }
}

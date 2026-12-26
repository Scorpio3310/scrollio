// Scrollio/Logi/UsageSource.swift  (flat for now; Step 5 moves under Usage/)
import Foundation

public enum UsageSource: Hashable {
    case buttonBinding
    /// The standard middle, back and forward buttons (2, 3, 4) that are set under that number.
    /// Nothing is diverted for them; a divert that is not Scrollio's is taken back.
    case standardButtons
    case globalScroll(ScrollRole)
    /// `key` is the stable identity used by Scrollio for the per-app entry.
    /// Currently `Application.path`. UsageSource does not require migration
    /// to bundleId; the key is opaque to UsageRegistry.
    case appScroll(key: String, role: ScrollRole)
}

public enum ScrollRole: Hashable, CaseIterable {
    case dash
    case slow
    case toggle
    case zoom
    case block
}

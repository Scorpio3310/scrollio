//
//  OptionsPlusDocument.swift
//  Scrollio
//
//  The settings of Logi Options+ as they are stored: one JSON document, read here into the
//  few parts Scrollio looks at. What they become in Scrollio is in `OptionsPlusImport.swift`;
//  where the document comes from, in `Scrollio/Logi/OptionsPlus/`. What the Actions Ring holds
//  is not in it: Options+ keeps that elsewhere (`OptionsPlusRings.swift`). Pure.
//
//  The document, as far as it is read:
//
//      {
//        "profile_keys": ["profile-420fd454-…", "profile-32b6bb0f-…"],
//        "profile-420fd454-…": {
//          "id": "420fd454-…", "applicationId": "420fd454-…",
//          "assignments": [
//            {"slotId": "mx-master-3-6b023_c83", "cardId": "…", "card": {…}},
//            {"slotId": "mx-master-3-6b023_thumb_wheel_adapter", "card": {…}},
//            {"slotId": "mx-master-3-6b023_mouse_settings", "card": {…}}, …
//          ]
//        },
//        "applications": {"applications": [{"applicationId": "32b6bb0f-…",
//          "applicationPath": "/System/Applications/Music.app", "bundleId": "com.apple.Music"}]}
//      }
//
//  - One profile is for every app (`generalProfile`), the others for one app each.
//  - A slot's name begins with its device: words, a "-" and the model number. Then comes the
//    button (`_c` and Logitech's control id) or the part it sets.
//  - A card says what the slot does. Options+ leaves out what has its default value: a
//    missing number is 0, a missing switch is off.
//
//  Options+ can change any of this with an update. A name or value that is not known is
//  passed over, whatever type it has; only a document without profiles is not understood,
//  and one that is nested too deeply to be parsed here (`json`).
//

import Foundation

/// Why nothing can be brought over from Logi Options+.
enum OptionsPlusProblem: Error, Equatable {
    /// Its settings are not on this Mac (any more).
    case notFound
    /// They could not be read; the system's own words, or none.
    case cannotRead(String)
    /// They are not in a form this version of Scrollio knows.
    case notUnderstood
    /// There is nothing for a mouse in them that Options+ does not do by itself.
    case nothingToBring
}

struct OptionsPlusDocument {

    /// A mouse the settings are for.
    struct Mouse: Equatable {
        /// What its slots begin with: "mx-master-3-6b023".
        let prefix: String
        /// "MX Master 3".
        let name: String
        /// "6b023": Logitech's number of the model.
        let model: String
    }

    /// A button and what it does.
    struct Slot {
        /// Logitech's control id: 82 middle, 83 back, 86 forward, 195 the gesture button.
        let control: Int
        let card: [String: Any]
    }

    /// The settings of one mouse in one profile.
    struct Profile {
        /// For every app; otherwise for the app below.
        let isGeneral: Bool
        /// Empty when Options+ knows none.
        let applicationPath: String
        let applicationBundleID: String?
        let applicationName: String
        /// The first of each button, by control id.
        let buttons: [Slot]
        let thumbWheel: [String: Any]?
        /// "mouseSettings" and "mouseScrollWheelSettings" of the cards.
        let pointer: [String: Any]?
        let wheel: [String: Any]?
    }

    /// The profile for every app has the same id on every Mac.
    static let generalProfile = "420fd454-0c36-499d-bde4-146823b16147"
    /// More assignments for one mouse, or more apps, is no document of Options+'s.
    static let maximumEntries = 1000
    /// Nor is one with more objects and lists in one another. A real one has about a dozen.
    static let maximumDepth = 100
    /// A device is a mouse when it has one of these: the middle, back or forward button.
    /// (Keyboards, the presenter, webcams and the Actions Ring have none of them.)
    private static let mouseControls: Set<Int> = [82, 83, 86]

    /// Every mouse with settings, by name.
    let mice: [Mouse]
    private let profilesByPrefix: [String: [Profile]]
    /// The rings, from their own files.
    var rings = OptionsPlusRings()
    /// Why the document itself is not here, while there are rings.
    private(set) var problem: OptionsPlusProblem?

    /// Only rings: the document is missing or cannot be used.
    init(rings: OptionsPlusRings, without problem: OptionsPlusProblem) {
        mice = []
        profilesByPrefix = [:]
        self.rings = rings
        self.problem = problem
    }

    /// Both of what Options+ keeps, as far as each is there.
    static func joined(
        _ document: Result<OptionsPlusDocument, OptionsPlusProblem>, with rings: OptionsPlusRings
    ) -> Result<OptionsPlusDocument, OptionsPlusProblem> {
        switch document {
        case .success(var document):
            document.rings = rings
            return .success(document)
        case .failure(let problem):
            return rings.rings.isEmpty ? .failure(problem) : .success(OptionsPlusDocument(rings: rings, without: problem))
        }
    }

    init(_ data: Data) throws {
        guard let root = Self.json(data),
              let keys = root["profile_keys"] as? [Any], keys.count <= Self.maximumEntries + 1 else {
            throw OptionsPlusProblem.notUnderstood
        }
        let applications = try Self.applications(in: root)
        var profiles: [(profile: [String: Any], application: Application?)] = []
        var seen: Set<String> = []
        for key in keys.compactMap({ $0 as? String }) where key.hasPrefix("profile-") {
            guard let profile = root[key] as? [String: Any], let id = profile["id"] as? String else { continue }
            if id == Self.generalProfile {
                guard seen.insert(id).inserted else { continue }
                profiles.insert((profile, nil), at: 0)
            } else {
                let application = profile["applicationId"] as? String ?? id
                guard seen.insert(application).inserted else { continue }
                profiles.append((profile, applications[application] ?? Application(profile)))
            }
        }
        guard let general = profiles.first, general.application == nil else { throw OptionsPlusProblem.notUnderstood }

        var slots: [[String: SlotsOfDevice]] = []
        for entry in profiles {
            slots.append(try Self.slots(in: entry.profile))
        }
        let prefixes = slots[0].filter { !Self.mouseControls.isDisjoint(with: $0.value.buttons.map(\.control)) }.keys.sorted()
        var names: [String: Int] = [:]
        mice = prefixes.map { prefix -> Mouse in
            let device = Self.device(of: prefix)
            // Two models of one name ("MX Master 3" has two numbers) are told apart.
            names[device.name, default: 0] += 1
            let count = names[device.name] ?? 1
            return Mouse(prefix: prefix, name: count == 1 ? device.name : "\(device.name) (\(count))", model: device.model)
        }.sorted { ($0.name, $0.prefix) < ($1.name, $1.prefix) }
        profilesByPrefix = Dictionary(uniqueKeysWithValues: prefixes.map { prefix in
            (prefix, zip(profiles, slots).compactMap { entry, slots -> Profile? in
                guard let device = slots[prefix] else { return nil }
                return Profile(
                    isGeneral: entry.application == nil,
                    applicationPath: entry.application?.path ?? "",
                    applicationBundleID: entry.application?.bundleID,
                    applicationName: entry.application?.name ?? "",
                    buttons: device.buttons.sorted { $0.control < $1.control },
                    thumbWheel: device.thumbWheel, pointer: device.pointer, wheel: device.wheel
                )
            })
        })
    }

    /// The JSON object in `data`; nil when it is none, or nested deeper than `maximumDepth`.
    ///
    /// JSONSerialization calls itself for every level and has a limit of its own, 512, but the
    /// document is read on a dispatch queue, whose threads have 512 KB of stack: about 480
    /// objects in one another run over that, which ends the app. So the levels are counted
    /// first, in the bytes. That holds for UTF-8, where a bracket or a quotation mark is one
    /// byte and nothing else has it; the other encodings JSON can have put zeros between, and
    /// a zero is in no JSON in UTF-8.
    static func json(_ data: Data) -> [String: Any]? {
        guard hasFewLevels(data) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func hasFewLevels(_ data: Data) -> Bool {
        return data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> Bool in
            var depth = 0
            var isInText = false
            var isEscaped = false
            for byte in bytes {
                if byte == 0 { return false }
                if isInText {
                    if isEscaped {
                        isEscaped = false
                    } else if byte == UInt8(ascii: "\\") {
                        isEscaped = true
                    } else if byte == UInt8(ascii: "\"") {
                        isInText = false
                    }
                    continue
                }
                switch byte {
                case UInt8(ascii: "\""): isInText = true
                case UInt8(ascii: "{"), UInt8(ascii: "["):
                    depth += 1
                    if depth > maximumDepth { return false }
                case UInt8(ascii: "}"), UInt8(ascii: "]"): depth -= 1
                default: break
                }
            }
            return true
        }
    }

    /// The profiles with settings for `mouse`, the one for every app first.
    func profiles(of mouse: Mouse) -> [Profile] {
        return profilesByPrefix[mouse.prefix] ?? []
    }

    // MARK: - Apps

    private struct Application {
        let path: String
        let bundleID: String?
        let name: String

        init(_ entry: [String: Any]) {
            path = entry["applicationPath"] as? String ?? ""
            bundleID = entry["bundleId"] as? String
            name = entry["name"] as? String ?? ""
        }
    }

    private static func applications(in root: [String: Any]) throws -> [String: Application] {
        let list = (root["applications"] as? [String: Any])?["applications"] as? [Any] ?? []
        guard list.count <= maximumEntries else { throw OptionsPlusProblem.notUnderstood }
        var applications: [String: Application] = [:]
        for case let entry as [String: Any] in list {
            guard let id = entry["applicationId"] as? String, applications[id] == nil else { continue }
            applications[id] = Application(entry)
        }
        return applications
    }

    // MARK: - Slots

    private struct SlotsOfDevice {
        var count = 0
        var buttons: [Slot] = []
        var thumbWheel: [String: Any]?
        var pointer: [String: Any]?
        var wheel: [String: Any]?
    }

    /// The assignments of a profile by the device they are for.
    private static func slots(in profile: [String: Any]) throws -> [String: SlotsOfDevice] {
        var devices: [String: SlotsOfDevice] = [:]
        for case let assignment as [String: Any] in profile["assignments"] as? [Any] ?? [] {
            guard let slot = assignment["slotId"] as? String, SettingsFile.bool(assignment["isDisabled"]) != true,
                  let (prefix, part) = parts(ofSlot: slot) else { continue }
            var card = assignment["card"] as? [String: Any] ?? [:]
            if card["id"] == nil { card["id"] = assignment["cardId"] }
            var device = devices[prefix] ?? SlotsOfDevice()
            device.count += 1
            guard device.count <= maximumEntries else { throw OptionsPlusProblem.notUnderstood }
            switch part {
            case .button(let control):
                if !device.buttons.contains(where: { $0.control == control }) {
                    device.buttons.append(Slot(control: control, card: card))
                }
            case .thumbWheel: device.thumbWheel = card
            case .pointer: device.pointer = card["mouseSettings"] as? [String: Any]
            case .wheel: device.wheel = card["mouseScrollWheelSettings"] as? [String: Any]
            }
            devices[prefix] = device
        }
        return devices
    }

    private enum Part {
        case button(Int), thumbWheel, pointer, wheel
    }

    /// (The longer endings first: "_mouse_scroll_wheel_settings" is not "_mouse_settings".)
    private static let partEndings: [(ending: String, part: Part)] = [
        ("_mouse_scroll_wheel_settings", .wheel), ("_thumb_wheel_adapter", .thumbWheel), ("_mouse_settings", .pointer),
    ]

    /// "mx-master-3-6b023_c83" as the device and what the slot sets; nil for a part Scrollio
    /// does not look at.
    private static func parts(ofSlot slot: String) -> (prefix: String, part: Part)? {
        for (ending, part) in partEndings where slot.hasSuffix(ending) && slot.count > ending.count {
            return (String(slot.dropLast(ending.count)), part)
        }
        guard let mark = slot.range(of: "_c", options: .backwards), mark.lowerBound > slot.startIndex else { return nil }
        let digits = slot[mark.upperBound...]
        guard !digits.isEmpty, digits.allSatisfy({ $0.isASCII && $0.isNumber }), let control = Int(digits) else { return nil }
        return (String(slot[..<mark.lowerBound]), .button(control))
    }

    // MARK: - Names

    /// Names Options+ shows for a device that its slots call something else.
    private static let names: [String: String] = [
        "mx-vertical-mini": "Lift", "mx-vertical-mini-for-business": "Lift for Business",
        "mx-master-cr": "MX Master", "mx-master-restage": "MX Master",
        "m575": "Ergo M575", "m575s": "Ergo M575S",
    ]

    /// "mx-master-3s-2b034": the name "MX Master 3S" and the model "2b034".
    static func device(of prefix: String) -> (name: String, model: String) {
        var words = prefix.split(separator: "-").map(String.init)
        let model = words.count > 1 ? words.removeLast() : ""
        if let name = names[words.joined(separator: "-")] {
            return (name, model)
        }
        let name = words.map { word -> String in
            switch word {
            case "mx", "ai", "pop": return word.uppercased()
            case "for": return word
            default:
                // "3s", "m650": a model's number.
                let number = word.first == "m" ? word.dropFirst() : word[...]
                return number.first?.isNumber == true ? word.uppercased() : word.prefix(1).uppercased() + word.dropFirst()
            }
        }.joined(separator: " ")
        return (name.isEmpty ? prefix : name, model)
    }
}

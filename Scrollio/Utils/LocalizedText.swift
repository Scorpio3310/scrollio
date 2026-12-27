//
//  LocalizedText.swift
//  Scrollio
//
//  Every text of the interface is looked up here. The app's own `NSLocalizedString` stands
//  in front of Foundation's in this module: a string the language in use does not have (yet)
//  is shown in English. Foundation answers with the key instead, and most keys of the
//  catalog are identifiers ("general-updates-header"), not text.
//
//  A string with a count ("%d apps on the list") has its plural forms in the catalog
//  (`variations` › `plural`), never in code: Slovenian has four, Japanese one. It is an
//  ordinary call, `String(format: NSLocalizedString(key, comment: ""), count)`: Foundation
//  picks the form for the number, by the rules of the language in use.
//

import Foundation

/// The text of `key` in the app's language, else in English, else `value`, else the key.
func NSLocalizedString(
    _ key: String, tableName: String? = nil, bundle: Bundle = .main, value: String = "", comment: String
) -> String {
    return LocalizedText.string(forKey: key, table: tableName, in: bundle, value: value)
}

enum LocalizedText {

    /// The language the app is written in: every string has it.
    static let sourceLanguage = "en"

    /// No text is this: it says that a table does not have the key.
    private static let missing = "\u{1}missing"

    private static let english = english(of: .main)

    static func english(of bundle: Bundle) -> Bundle? {
        return self.bundle(of: sourceLanguage, in: bundle)
    }

    /// The texts of one language, whatever the app speaks.
    static func bundle(of language: String, in bundle: Bundle) -> Bundle? {
        return bundle.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:))
    }

    static func string(forKey key: String, table: String? = nil, in bundle: Bundle = .main, value: String = "") -> String {
        let source = bundle === Bundle.main ? english : english(of: bundle)
        return string(forKey: key, table: table, in: bundle, english: source, value: value)
    }

    static func string(forKey key: String, table: String? = nil, in bundle: Bundle, english: Bundle?, value: String = "") -> String {
        let text = bundle.localizedString(forKey: key, value: missing, table: table)
        guard text == missing else { return text }
        return english?.localizedString(forKey: key, value: value, table: table) ?? (value.isEmpty ? key : value)
    }

    /// The English text of `key`, whatever language the app speaks: for comparing with a name
    /// that is written in English (the suggested rings' file).
    static func englishString(forKey key: String) -> String {
        return english?.localizedString(forKey: key, value: key, table: nil) ?? key
    }

    /// The app speaks English. (For a layout that has to give other languages more room than
    /// English needs, and leaves English as it is.)
    static let isEnglish = (Bundle.main.preferredLocalizations.first ?? sourceLanguage) == sourceLanguage

    /// What ends a sentence that code puts together.
    static var fullStop: String {
        let language = Bundle.main.preferredLocalizations.first ?? sourceLanguage
        return language.hasPrefix("ja") || language.hasPrefix("zh") ? "。" : "."
    }

    /// Sentences one after the other in one text. A space goes between them, but not after
    /// the full-width full stop of Chinese and Japanese, which has its room in it.
    static func joined(_ sentences: [String]) -> String {
        return sentences.filter { !$0.isEmpty }.reduce(into: "") { text, sentence in
            if let last = text.last, !"。！？".contains(last) {
                text += " "
            }
            text += sentence
        }
    }
}

extension Unicode.Scalar {

    /// A character of Chinese or Japanese, which are written without spaces.
    var isIdeographOrKana: Bool {
        return properties.isIdeographic || (0x3040...0x30FF).contains(value)
    }

    /// A syllable of Korean.
    var isHangul: Bool {
        return (0xAC00...0xD7A3).contains(value)
    }
}

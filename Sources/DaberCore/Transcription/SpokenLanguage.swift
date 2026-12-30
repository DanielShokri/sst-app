import Foundation

/// The languages the user can dictate in, and their names. Pure, so it is
/// tested.
package enum SpokenLanguage {
    /// The codes the model hears.
    package static let supported = TranscriptionModel.tinyASR.languages

    /// `code` as the model knows it, or nil: a typo in a hand edit, or a
    /// language saved for an older version's models, counts as Automatic.
    static func usable(_ code: String?) -> String? {
        code.map { $0.lowercased() }.flatMap { supported.contains($0) ? $0 : nil }
    }

    /// `code`'s name in the user's language: "Hebrew", "עברית".
    package static func displayName(_ code: String, locale: Locale = .current) -> String {
        guard let name = locale.localizedString(forLanguageCode: code) else { return code }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    /// Whether `text` reads from the right: its first letter is Hebrew.
    static func isRightToLeft(_ text: String) -> Bool {
        text.unicodeScalars.first { $0.properties.isAlphabetic }
            .map { (0x0590...0x05FF).contains($0.value) || (0xFB1D...0xFB4F).contains($0.value) } ?? false
    }
}

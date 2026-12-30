/// Spoken-language preferences (#43).
///
/// The `settings.json` field for this feature; see `Settings`. Give each new
/// field a default and decode it in `init(from:)` with
/// `decodeIfPresent(…) ?? default`, so older files and `{}` still load.
struct LanguageSettings: Codable, Equatable {
    /// An ISO 639-1 code, "he" or "en", or nil for Automatic: each dictation's
    /// language is detected.
    var code: String?

    init() {}

    private enum OldKeys: String, CodingKey { case spoken }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        code = try c.decodeIfPresent(String.self, forKey: .code)
        // Older versions kept a list of languages for Automatic to choose
        // among. A list with only one the model hears means that language.
        if code == nil {
            let old = try decoder.container(keyedBy: OldKeys.self)
            let spoken = (try? old.decodeIfPresent([String].self, forKey: .spoken)) ?? nil
            let known = Set((spoken ?? []).compactMap(SpokenLanguage.usable))
            if known.count == 1 { code = known.first }
        }
    }
}

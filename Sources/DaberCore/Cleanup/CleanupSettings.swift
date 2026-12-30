/// How much of the way people speak is tidied before the text is inserted.
///
/// The `settings.json` field for this feature; see `Settings`. Give each new
/// field a default and decode it in `init(from:)` with
/// `decodeIfPresent(…) ?? default`, so older files and `{}` still load.
struct CleanupSettings: Codable, Equatable {
    enum Mode: String, Codable, CaseIterable, Sendable {
        /// The model's words as they are.
        case off
        /// `SpeechCleaner`: no "um", no stutters. Every language, no delay.
        case basic
        /// Basic, then Apple's on-device model for grammar and false starts,
        /// where it knows the language.
        case full
    }

    /// An unknown name decodes to the default.
    var mode = Mode.full

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(String.self, forKey: .mode).flatMap(Mode.init(rawValue:)) ?? .full
    }
}

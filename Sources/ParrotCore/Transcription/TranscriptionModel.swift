import Foundation

/// The speech model: its files' size and the languages it hears. Parrot runs
/// one, tinyasr; `TinyASRFile` lists what it downloads.
package struct TranscriptionModel: Equatable, Sendable {
    package let id: String
    let displayName: String
    let sizeMB: Int
    /// ISO 639-1 codes.
    let languages: [String]

    package static let tinyASR = TranscriptionModel(
        id: "tinyasr-he-en",
        displayName: "tinyasr",
        sizeMB: 77,
        languages: ["he", "en"]
    )
}

import Foundation

/// A speech-to-text engine. Called from the main actor; implementations do
/// their work elsewhere (`TinyASRTranscriber` is an actor).
///
/// Each engine takes what it can from `TranscriptionContext` and ignores the
/// rest. Every engine gets the dictionary's replacement pass afterwards
/// regardless.
protocol Transcriber: Sendable {
    func transcribe(_ audio: [Float], context: TranscriptionContext) async throws -> Transcript
}

enum TranscriberError: Error {
    case notLoaded
}

/// What the transcriber is told about the dictation beyond the audio.
/// Features fill these fields; engines use what they support.
package struct TranscriptionContext: Equatable, Sendable {
    /// Spoken language as an ISO 639-1 code, or nil to let the engine decide
    /// (the Language setting's Automatic).
    var language: String?
    /// Natural text in `language` that biases the model toward expected
    /// words, such as the dictionary's example sentence, or nil for none.
    /// tinyasr takes no prompt and ignores it.
    package var prompt: String?
    /// Canonical spellings the user expects, for engines that take a word
    /// list. Empty for none. tinyasr ignores it.
    var vocabulary: [String]
    /// Example sentences by language code, for an engine that learns the
    /// language only when it hears it: with `language` nil it takes the
    /// sentence for the language it settled on, never one in another
    /// language. Empty for none.
    package var examples: [String: String]

    init(
        language: String? = nil,
        prompt: String? = nil,
        vocabulary: [String] = [],
        examples: [String: String] = [:]
    ) {
        self.language = language
        self.prompt = prompt
        self.vocabulary = vocabulary
        self.examples = examples
    }
}

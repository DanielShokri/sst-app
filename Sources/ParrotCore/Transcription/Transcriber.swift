import Foundation

/// A speech-to-text engine. Called from the main actor; implementations do
/// their work elsewhere (WhisperKitTranscriber is an actor).
///
/// Each engine takes what it can from `TranscriptionContext` and ignores the
/// rest: Whisper conditions on `prompt`; engines with a vocabulary input (for
/// example contextual strings in Apple Speech) take `vocabulary`. Every engine
/// gets the dictionary's replacement pass afterwards regardless.
protocol Transcriber: Sendable {
    var modelID: String { get }
    func transcribe(_ audio: [Float], context: TranscriptionContext) async throws -> Transcript
}

/// A transcriber whose model loads before the first dictation and is freed
/// when another replaces it (#43). `TranscriptionModel.makeTranscriber` picks the one for
/// a model.
protocol LoadableTranscriber: Transcriber {
    /// Loads the model, downloading it first if needed. `progress` gets the
    /// download's fraction done, 0 to 1. Does nothing once loaded.
    func warmUp(progress: (@Sendable (Double) -> Void)?) async throws
    /// Frees the model for good: a later `warmUp` loads nothing.
    func unload() async
}

extension LoadableTranscriber {
    func warmUp() async throws { try await warmUp(progress: nil) }
}

extension TranscriptionModel {
    func makeTranscriber() -> any LoadableTranscriber {
        switch engine {
        case .whisperKit: return WhisperKitTranscriber(model: self)
        case .tinyASR: return TinyASRTranscriber(model: self)
        }
    }

    /// True if the model is already on this Mac.
    var isCached: Bool {
        switch engine {
        case .whisperKit: return WhisperKitTranscriber.isCached(self)
        case .tinyASR: return TinyASRTranscriber.isCached()
        }
    }
}

/// What the transcriber is told about the dictation beyond the audio.
/// Features fill these fields; engines use what they support.
package struct TranscriptionContext: Equatable, Sendable {
    /// Spoken language as an ISO 639-1 code, or nil to let the engine decide
    /// (the Language setting's Automatic).
    var language: String?
    /// Natural text in `language` that biases the model toward expected
    /// words, such as the dictionary's example sentence, or nil for none.
    /// Never a bare list of terms: Whisper ignores a list (#23).
    package var prompt: String?
    /// Canonical spellings the user expects, for engines that take a word
    /// list. Empty for none. Whisper ignores it and uses `prompt`.
    var vocabulary: [String]
    /// Example sentences by language code, for an engine that learns the
    /// language only when it hears it: with `language` nil it takes the
    /// sentence for the language it settled on, never one in another
    /// language. Empty for none.
    package var examples: [String: String]
    /// The languages the user speaks, most used first, which Automatic
    /// trusts at any probability. Empty for the Mac's preferred languages.
    package var spokenLanguages: [String]

    init(
        language: String? = nil,
        prompt: String? = nil,
        vocabulary: [String] = [],
        examples: [String: String] = [:],
        spokenLanguages: [String] = []
    ) {
        self.language = language
        self.prompt = prompt
        self.vocabulary = vocabulary
        self.examples = examples
        self.spokenLanguages = spokenLanguages
    }
}

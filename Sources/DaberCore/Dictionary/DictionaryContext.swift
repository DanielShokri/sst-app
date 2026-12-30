import Foundation

/// Fills a dictation's `TranscriptionContext` from the dictionary: the example
/// sentence for the active language as the prompt, and the canonical spellings
/// as the vocabulary. In Automatic the language is unknown until the engine
/// hears it, so every example sentence goes along and the engine picks the one
/// for the language it settled on.
package struct DictionaryContext {
    let store: DictionaryStore
    /// The language being spoken, when known. Without it the prompt is left
    /// to the engine, from `examples`.
    let language: String?
    /// The example sentences, by language code, from `settings.json`
    /// (`dictionary.examples`).
    let examples: [String: String]

    package init(store: DictionaryStore, language: String?, examples: [String: String] = [:]) {
        self.store = store
        self.language = language
        self.examples = examples
    }

    package func context() -> TranscriptionContext {
        TranscriptionContext(
            language: language,
            prompt: UserDictionary(examples: examples).example(for: language),
            vocabulary: store.current().dictionary.vocabulary,
            examples: language == nil ? examples : [:]
        )
    }
}

import XCTest
@testable import ParrotCore

final class DictionaryContextTests: XCTestCase {
    // MARK: Context

    func testContextGivesThePromptOnlyForAKnownMatchingLanguage() throws {
        let dir = try TemporaryDirectory()
        let file = dir.url.appendingPathComponent("dictionary")
        try "PostHog  post hog\n".write(to: file, atomically: true, encoding: .utf8)
        let store = DictionaryStore(file: file, log: { _ in })
        // From settings.json, not the dictionary file.
        let examples = ["en": "I opened PostHog."]

        let english = DictionaryContext(store: store, language: "en", examples: examples).context()
        XCTAssertEqual(english, TranscriptionContext(language: "en", prompt: "I opened PostHog.", vocabulary: ["PostHog"]))

        // Automatic: no prompt yet; the examples go along for the engine to pick from.
        let unknown = DictionaryContext(store: store, language: nil, examples: examples).context()
        XCTAssertNil(unknown.prompt)
        XCTAssertNil(unknown.language)
        XCTAssertEqual(unknown.examples, ["en": "I opened PostHog."])

        XCTAssertNil(DictionaryContext(store: store, language: "pt", examples: examples).context().prompt)
        XCTAssertNil(DictionaryContext(store: store, language: "en").context().prompt, "no examples, no prompt")
    }
}

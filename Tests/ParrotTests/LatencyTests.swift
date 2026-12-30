import XCTest
@testable import ParrotCore

@MainActor
final class LatencyLogTests: XCTestCase {
    func testLineHasEveryStageAndNoText() {
        let result = DictationResult(
            captureDuration: 5.3,
            transcriptionTime: 0.13,
            charCount: 74,
            captureStop: 0.003,
            transcriber: TranscriberTimings(
                audioSeconds: 4.4, preprocessing: 0.004, encoder: 0.014, decoder: 0.110,
                postprocessing: 0.001, total: 0.129, windows: 1, tokens: 17, fallbacks: 0
            ),
            processing: 0.0004,
            delivery: 0.002,
            releaseToText: 0.140
        )
        XCTAssertEqual(
            LatencyLog.line(for: result),
            "⏱ 140 ms release→text · 5.3 s audio · stop 3 · pre 4 · enc 14 · dec 110 · post 1 · process 0 · deliver 2 ms · trimmed to 4.4 s · 17 tokens · 1 window · 0 fallbacks"
        )
    }

    func testLineHasLanguageAndDetection() {
        let result = DictationResult(
            captureDuration: 2,
            transcriptionTime: 0.3,
            charCount: 10,
            transcriber: TranscriberTimings(
                audioSeconds: 2, preprocessing: 0.001, languageDetection: 0.090, encoder: 0.050, decoder: 0.150,
                postprocessing: 0.001, total: 0.292, language: "pt", windows: 1, tokens: 9, fallbacks: 0
            ),
            releaseToText: 0.3
        )
        XCTAssertEqual(
            LatencyLog.line(for: result),
            "⏱ 300 ms release→text · 2.0 s audio · stop 0 · pre 1 · detect 90 · enc 50 · dec 150 · post 1 · process 0 · deliver 0 ms · lang pt · 9 tokens · 1 window · 0 fallbacks"
        )
    }

    func testLineWithoutEngineTimings() {
        let result = DictationResult(captureDuration: 2, transcriptionTime: 0.2, charCount: 10, releaseToText: 0.21)
        XCTAssertEqual(
            LatencyLog.line(for: result),
            "⏱ 210 ms release→text · 2.0 s audio · stop 0 · transcribe 200 · process 0 · deliver 0 ms"
        )
    }

    func testLineWithPressToFirstSample() {
        let result = DictationResult(
            captureDuration: 2, transcriptionTime: 0.2, charCount: 10, releaseToText: 0.21, pressToFirstSample: 0.1724
        )
        XCTAssertEqual(
            LatencyLog.line(for: result),
            "⏱ 210 ms release→text · 2.0 s audio · press→first sample 172 ms · stop 0 · transcribe 200 · process 0 · deliver 0 ms"
        )
    }

    func testLogsOnFinish() {
        var lines: [String] = []
        let log = LatencyLog { lines.append($0) }
        log.dictationFinished(DictationResult(captureDuration: 1, transcriptionTime: 0.1, charCount: 3))
        XCTAssertEqual(lines.count, 1)
    }
}

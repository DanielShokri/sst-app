import XCTest
@testable import ParrotCore

final class SpeechCleanerTests: XCTestCase {
    private func check(_ said: String, _ cleaned: String, line: UInt = #line) {
        XCTAssertEqual(SpeechCleaner.clean(said), cleaned, line: line)
    }

    func testRemovesFillers() {
        check("I um think uh we should go", "I think we should go")
        check("I, um, think we should go.", "I think we should go.")
        check("Um, so we should go.", "So we should go.")
        check("We should go, um.", "We should go.")
        check("We should go. Uhh, tomorrow.", "We should go. Tomorrow.")
        check("Um... yes", "Yes")
        check("Um.", "")
    }

    func testRemovesHebrewFillers() {
        check("אני אממ חושב אה שכדאי ללכת", "אני חושב שכדאי ללכת")
        check("אני, אממ, חושב שכדאי ללכת.", "אני חושב שכדאי ללכת.")
        check("אהה, בוא נלך.", "בוא נלך.")
    }

    func testRemovesStutters() {
        check("I I think the the plan works", "I think the plan works")
        check("The the plan works.", "The plan works.")
        check("I, I think so.", "I think so.")
        check("I um I think so.", "I think so.")
        check("אני אני חושב שזה של של דני", "אני חושב שזה של דני")
    }

    func testLeavesWhatCanBeMeant() {
        for text in [
            "It was very very good.", "He had had enough.", "What it is is a bug.", "I like it, you know.",
            "אם אמם תגיע נצא", "לאט לאט", "כן, כן, הבנתי", "Uh-huh, the umbrella.", "Log in in the morning.",
            "Give it to a, b and c.", "Is it \"the\" the?", "", "3.5 - 4",
        ] {
            check(text, text)
        }
    }
}

final class RewriteCheckTests: XCTestCase {
    private let said = "so I was going to say that we should should probably move the meeting to Tuesday no Wednesday"

    func testAcceptsATidiedDictation() {
        let tidy = "I was going to say that we should probably move the meeting to Wednesday."
        XCTAssertEqual(RewriteCheck.accept(tidy, of: said), tidy)
        XCTAssertEqual(RewriteCheck.accept("\"\(tidy)\"\n", of: said), tidy)
    }

    func testRefusesAnythingElse() {
        XCTAssertNil(RewriteCheck.accept("", of: said))
        XCTAssertNil(RewriteCheck.accept("Move the meeting.", of: said))
        XCTAssertNil(RewriteCheck.accept("Sorry, I can't help with that request because it is not something I do.", of: said))
        XCTAssertNil(RewriteCheck.accept("The capital of France is Paris.", of: "what is the capital of France"))
        XCTAssertNil(RewriteCheck.accept("I think we should ship it today.", of: "I think we should not ship it today"))
    }
}

final class CleanupProcessorTests: XCTestCase {
    private struct Fake: TranscriptRewriter {
        var answer: String?
        var delay: TimeInterval = 0
        func rewrite(_ text: String, language: String) async -> String? {
            // Like a model that doesn't notice it was cancelled.
            if delay > 0 { await withCheckedContinuation { done in
                DispatchQueue.global().asyncAfter(deadline: .now() + delay) { done.resume() }
            } }
            return language == "en" ? answer : nil
        }
        func prepare() async {}
    }

    private func run(_ mode: CleanupSettings.Mode, _ fake: Fake, language: String = "en", timeout: TimeInterval = 5) async -> String {
        var timings = TranscriberTimings(audioSeconds: 1)
        timings.language = language
        let processor = CleanupProcessor(mode: { mode }, rewriter: fake, timeout: timeout)
        return await processor.process(Transcript(text: "um we was going to the shop", timings: timings)).text
    }

    func testModes() async {
        let fake = Fake(answer: "We were going to the shop.")
        let off = await run(.off, fake), basic = await run(.basic, fake), full = await run(.full, fake)
        XCTAssertEqual(off, "um we was going to the shop")
        XCTAssertEqual(basic, "we was going to the shop")
        XCTAssertEqual(full, "We were going to the shop.")
    }

    func testFullFallsBackToBasic() async {
        let basic = "we was going to the shop"
        let good = "We were going to the shop."
        let failed = await run(.full, Fake(answer: nil))
        let hebrew = await run(.full, Fake(answer: good), language: "he")
        let invented = await run(.full, Fake(answer: "Which shop do you mean? I can help you."))
        XCTAssertEqual([failed, hebrew, invented], [basic, basic, basic])

        let started = Date()
        let slow = await run(.full, Fake(answer: good, delay: 3), timeout: 0.1)
        XCTAssertEqual(slow, basic)
        XCTAssertLessThan(Date().timeIntervalSince(started), 2)
    }

    /// Whatever this Mac has, asking must be safe.
    func testAppleRewriterAnswersOrDeclines() async {
        let rewriter = AppleRewriter()
        await rewriter.prepare()
        XCTAssertFalse(AppleRewriter.status.note.isEmpty)
        if case .available = AppleRewriter.status { return }
        let answer = await rewriter.rewrite("we was going to the shop", language: "en")
        XCTAssertNil(answer)
    }
}

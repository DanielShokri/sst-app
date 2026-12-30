import Foundation

/// Tidies each transcript as the Cleanup setting says. Runs before the
/// dictionary, whose spellings have the last word.
///
/// Full cleanup never costs a dictation: if the model is missing, slow, or
/// returns something that isn't the dictation tidied, the result of Basic is
/// used.
struct CleanupProcessor: TranscriptProcessor {
    /// Longer than this, the model would keep the user waiting.
    static let maxRewriteLength = 800
    /// Fewer words than this have no grammar to fix.
    static let minRewriteWords = 5

    /// Read for each dictation, so a change applies to the next one.
    let mode: @MainActor @Sendable () -> CleanupSettings.Mode
    var rewriter: any TranscriptRewriter = AppleRewriter()
    /// Seconds to wait for the model.
    var timeout: TimeInterval = 4

    func process(_ transcript: Transcript) async -> Transcript {
        let mode = await self.mode()
        guard mode != .off else { return transcript }
        var out = transcript
        out.text = SpeechCleaner.clean(transcript.text)

        guard mode == .full, let language = transcript.timings?.language,
              out.text.count <= Self.maxRewriteLength,
              RewriteCheck.words(out.text).count >= Self.minRewriteWords
        else { return out }
        let basic = out.text
        let rewriter = self.rewriter
        let rewrite = await Self.firstResult(within: timeout) { await rewriter.rewrite(basic, language: language) }
        if let rewrite {
            if let accepted = RewriteCheck.accept(rewrite, of: basic) {
                out.text = accepted
            } else {
                Log.info("cleanup: the model changed too much; kept the dictation")
            }
        }
        return out
    }

    /// `work`'s result, or nil once `seconds` have passed. Doesn't wait for
    /// `work` to notice it was cancelled, as a task group would.
    private static func firstResult(
        within seconds: TimeInterval,
        _ work: @escaping @Sendable () async -> String?
    ) async -> String? {
        let race = AsyncStream<String?> { stream in
            let working = Task {
                stream.yield(await work())
                stream.finish()
            }
            let clock = Task {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                Log.info("cleanup: the model took too long; kept the dictation")
                stream.yield(nil)
                stream.finish()
            }
            stream.onTermination = { _ in
                working.cancel()
                clock.cancel()
            }
        }
        for await result in race { return result }
        return nil
    }
}

/// Warms the model up while the user is still speaking.
@MainActor
final class CleanupWarmUp: DictationObserver {
    private let processor: CleanupProcessor

    init(_ processor: CleanupProcessor) { self.processor = processor }

    func dictationStarted() {
        guard processor.mode() == .full else { return }
        let rewriter = processor.rewriter
        Task { await rewriter.prepare() }
    }
}

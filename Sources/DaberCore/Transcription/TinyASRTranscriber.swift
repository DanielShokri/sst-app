import Foundation
import TinyASR

/// Runs tinyasr (https://github.com/dkaraush/tinyasr) on the CPU.
///
/// tinyasr hears one language per recording, so each dictation is decoded in
/// one: the Language setting, or whichever language tinylid hears. Words of
/// the other language inside it come out less reliably.
actor TinyASRTranscriber: Transcriber {
    private let model = TranscriptionModel.tinyASR
    private var engine: TinyASREngine?

    static func isCached() -> Bool {
        TinyASRFile.all.allSatisfy { $0.isPresent(in: TinyASRFile.directory) }
    }

    /// Loads the model, downloading it first if needed. `progress` gets the
    /// download's fraction done, 0 to 1. Does nothing once loaded.
    func warmUp(progress: (@Sendable (Double) -> Void)? = nil) async throws {
        if engine != nil { return }
        Log.info("loading \(model.id)...")
        try await TinyASRFile.fetchMissing(progress: progress)
        try Task.checkCancellation()
        // The await let other calls in, and one may have loaded the engine.
        if engine != nil { return }
        let directory = TinyASRFile.directory
        engine = try TinyASREngine(
            packs: TinyASRFile.packs.map { ($0.languages, $0.location(in: directory)) },
            vad: TinyASRFile.vad.location(in: directory),
            detector: TinyASRFile.detector.location(in: directory),
            threads: Self.threads
        )
        Log.info("✓ \(model.id) ready")
    }

    /// Uses `context.language`, or detects which language is spoken when it
    /// is nil. The prompt and vocabulary are ignored; the dictionary's replacements still apply
    /// afterwards.
    func transcribe(_ audio: [Float], context: TranscriptionContext) async throws -> Transcript {
        if engine == nil { try await warmUp() }
        guard let engine else { throw TranscriberError.notLoaded }

        let started = CFAbsoluteTimeGetCurrent()
        var timings = TranscriberTimings(audioSeconds: Double(audio.count) / AudioCapture.targetSampleRate)
        let language: String
        if let code = context.language, SpokenLanguage.supported.contains(code) {
            language = code
        } else {
            let heard = try engine.detect(audio, among: SpokenLanguage.supported)
            timings.languageDetection = CFAbsoluteTimeGetCurrent() - started
            guard let heard else {
                // Nobody spoke.
                timings.total = timings.languageDetection
                return Transcript(text: "", timings: timings)
            }
            Log.info("language: \(heard)")
            language = heard
        }

        let text = try engine.transcribe(audio, language: language)
        timings.total = CFAbsoluteTimeGetCurrent() - started
        timings.decoder = timings.total - timings.languageDetection
        timings.language = language
        return Transcript(text: text, timings: timings)
    }

    /// The performance cores, up to four: tinyasr's steps wait for their
    /// slowest thread, so efficiency cores would slow it down.
    private static let threads: Int = {
        var cores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0) == 0 else { return 1 }
        return min(4, max(1, Int(cores)))
    }()
}

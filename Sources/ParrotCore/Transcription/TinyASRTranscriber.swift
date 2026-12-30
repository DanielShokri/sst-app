import Foundation
import TinyASR

/// Runs tinyasr (https://github.com/dkaraush/tinyasr) on the CPU.
///
/// tinyasr hears one language per recording, so each dictation is decoded in
/// one: the Language setting, or whichever language tinylid hears. Words of
/// the other language inside it come out less reliably.
actor TinyASRTranscriber: LoadableTranscriber {
    let modelID: String
    private let model: TranscriptionModel
    private var engine: TinyASREngine?
    /// Set by `unload`: this transcriber was replaced and loads nothing more.
    private var retired = false

    init(model: TranscriptionModel) {
        self.modelID = model.id
        self.model = model
    }

    static func isCached() -> Bool {
        TinyASRFile.all.allSatisfy { $0.isPresent(in: TinyASRFile.directory) }
    }

    func warmUp(progress: (@Sendable (Double) -> Void)?) async throws {
        if engine != nil || retired { return }
        Log.info("loading \(model.id)...")
        try await TinyASRFile.fetchMissing(progress: progress)
        try Task.checkCancellation()
        // The await let other calls in: one may have loaded the engine, or
        // replaced this transcriber.
        if engine != nil || retired { return }
        let directory = TinyASRFile.directory
        engine = try TinyASREngine(
            packs: TinyASRFile.packs.map { ($0.languages, $0.location(in: directory)) },
            vad: TinyASRFile.vad.location(in: directory),
            detector: TinyASRFile.detector.location(in: directory),
            threads: Self.threads
        )
        Log.info("✓ \(model.id) ready")
    }

    func unload() {
        retired = true
        engine = nil
    }

    /// Uses `context.language` and `context.spokenLanguages`. The prompt and
    /// vocabulary are ignored; the dictionary's replacements still apply
    /// afterwards.
    func transcribe(_ audio: [Float], context: TranscriptionContext) async throws -> Transcript {
        if engine == nil { try await warmUp(progress: nil) }
        guard let engine else { throw TranscriberError.notLoaded }

        let started = CFAbsoluteTimeGetCurrent()
        var timings = TranscriberTimings(audioSeconds: Double(audio.count) / AudioCapture.targetSampleRate)
        let language: String
        switch Self.plan(for: context, model: model) {
        case .fixed(let code):
            language = code
        case .detect(let among):
            let heard = try engine.detect(audio, among: among)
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

    enum Plan: Equatable {
        case fixed(String)
        case detect([String])
    }

    /// The language to decode in, or those to choose among. Unlike Whisper,
    /// the model has only a few languages, so until the user edits the
    /// Languages list all of them compete, even one the Mac isn't set to.
    static func plan(for context: TranscriptionContext, model: TranscriptionModel) -> Plan {
        let spoken = context.spokenLanguages.isEmpty ? model.languages : context.spokenLanguages
        switch SpokenLanguage.plan(setting: context.language, spoken: spoken, model: model) {
        case .fixed(let code): return .fixed(code)
        case .detect(let among) where !among.isEmpty: return .detect(among)
        case .detect, .none: return .detect(model.languages)
        }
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

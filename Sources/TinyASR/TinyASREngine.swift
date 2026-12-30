import CTinyASR
import Foundation

/// tinyasr's recognizers and its language detector, loaded from files.
///
/// One recognizer per language pack; each language belongs to one pack. Calls
/// block and are not thread-safe: use an instance from one actor.
package final class TinyASREngine {
    /// The language packs, by the languages each is used for.
    private let packs: [(languages: [String], handle: OpaquePointer)]
    private let detector: OpaquePointer

    /// `packs` maps a pack's file to the languages to use it for. `threads`
    /// should be the number of performance cores, at most.
    package init(packs files: [(languages: [String], url: URL)], vad: URL, detector detectorFile: URL, threads: Int) throws {
        let threads = UInt32(max(1, threads))
        var loaded: [(languages: [String], handle: OpaquePointer)] = []
        var error = [CChar](repeating: 0, count: 512)
        do {
            for file in files {
                guard let handle = tinyasr_load_file(file.url.path, vad.path, &error, error.count) else {
                    throw TinyASRError.load(file.url.lastPathComponent, Self.string(error))
                }
                tinyasr_set_threads(handle, threads)
                loaded.append((file.languages, handle))
            }

            let model = try Data(contentsOf: detectorFile)
            guard let handle = model.withUnsafeBytes({
                tinylid_load($0.bindMemory(to: UInt8.self).baseAddress, $0.count)
            }) else {
                throw TinyASRError.load(detectorFile.lastPathComponent, "not a language detection model")
            }
            tinylid_set_threads(handle, threads)
            do {
                let speech = try Data(contentsOf: vad)
                let status = speech.withUnsafeBytes {
                    tinylid_set_vad(handle, $0.bindMemory(to: UInt8.self).baseAddress, $0.count)
                }
                guard status == 0 else {
                    throw TinyASRError.load(vad.lastPathComponent, "not a voice detection model")
                }
            } catch {
                tinylid_free(handle)
                throw error
            }
            detector = handle
            packs = loaded
        } catch {
            loaded.forEach { tinyasr_free($0.handle) }
            throw error
        }
    }

    deinit {
        packs.forEach { tinyasr_free($0.handle) }
        tinylid_free(detector)
    }

    /// Which of `languages` is spoken in `samples` (16 kHz mono), or nil when
    /// nobody speaks. The likeliest is returned even if it is none of them.
    package func detect(_ samples: [Float], among languages: [String]) throws -> String? {
        var code = [CChar](repeating: 0, count: 32)
        let status = tinylid_detect(detector, samples, samples.count, languages.joined(separator: ","), &code, code.count, nil)
        guard status >= 0 else { throw TinyASRError.detection }
        return status == 1 ? Self.string(code) : nil
    }

    /// The text spoken in `samples` (16 kHz mono) in `language`; empty when
    /// nobody speaks.
    package func transcribe(_ samples: [Float], language: String) throws -> String {
        guard let pack = packs.first(where: { $0.languages.contains(language) }) else {
            throw TinyASRError.unsupportedLanguage(language)
        }
        var error = [CChar](repeating: 0, count: 512)
        guard let file = tinyasr_file_new(pack.handle, language, 0, &error, error.count) else {
            throw TinyASRError.recognition(Self.string(error))
        }
        defer { tinyasr_file_free(file) }
        tinyasr_file_push(file, samples, samples.count)
        tinyasr_file_finish(file)

        var words: [TinyASRWord] = []
        // Each string belongs to `file` and lasts until its next call.
        while let json = tinyasr_file_next(file) {
            words += try TinyASRWord.decode(String(cString: json))
        }
        return TinyASRWord.text(words)
    }

    private static func string(_ buffer: [CChar]) -> String {
        buffer.withUnsafeBufferPointer { $0.baseAddress.map { String(cString: $0) } ?? "" }
    }
}

/// One recognized word, as tinyasr reports it.
package struct TinyASRWord: Decodable, Equatable {
    package let text: String
    /// True when the word continues the previous one, with no space between.
    package let join: Bool?

    package static func decode(_ json: String) throws -> [TinyASRWord] {
        try JSONDecoder().decode([TinyASRWord].self, from: Data(json.utf8))
    }

    package static func text(_ words: [TinyASRWord]) -> String {
        var out = ""
        for word in words {
            if !out.isEmpty, word.join != true { out += " " }
            out += word.text
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

package enum TinyASRError: Error, Equatable, CustomStringConvertible {
    case load(String, String)
    case detection
    case recognition(String)
    case unsupportedLanguage(String)

    package var description: String {
        switch self {
        case .load(let file, let reason): return "couldn't load \(file): \(reason)"
        case .detection: return "language detection failed"
        case .recognition(let reason): return "recognition failed: \(reason)"
        case .unsupportedLanguage(let code): return "no language pack for \(code)"
        }
    }
}

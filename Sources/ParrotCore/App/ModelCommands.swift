import Foundation

/// Behind `parrot models list` and `parrot models download`.
public enum ModelCommands {
    public static func list() {
        let model = TranscriptionModel.tinyASR
        let state = TinyASRTranscriber.isCached() ? "downloaded" : "not downloaded yet"
        print("\(model.id)  \(model.sizeMB) MB  [\(model.languages.joined(separator: ","))]  \(state)")
    }

    public static func download() throws {
        let transcriber = TinyASRTranscriber()
        let sem = DispatchSemaphore(value: 0)
        var capturedError: Error?
        Task.detached {
            do { try await transcriber.warmUp() } catch { capturedError = error }
            sem.signal()
        }
        sem.wait()
        if let e = capturedError { throw e }
    }
}

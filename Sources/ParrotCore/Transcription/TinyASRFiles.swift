import CGunzip
import CryptoKit
import Foundation

/// One of the files tinyasr needs, as its authors publish them: gzipped, and
/// checked against a pinned checksum before it is unpacked.
struct TinyASRFile: Equatable {
    /// The unpacked file's name. The download adds ".gz".
    let name: String
    let sha256: String
    /// Bytes to download.
    let size: Int
    /// The languages to recognize with it; empty for the shared files.
    var languages: [String] = []
    /// Whether Hugging Face has this same version of the file.
    var isOnHuggingFace = true

    /// The tinyasr commit the files match. scripts/build-tinyasr.sh builds the
    /// library from the same one, so the two always match.
    static let revision = "c2e03f26442ab2e4b9e14c3919a85eede2f86d84"

    /// Hebrew has a pack of its own. For English this pack beat the one
    /// shared with Spanish, Italian and Portuguese on 200 FLEURS recordings:
    /// 8.1% of words wrong against 9.3%.
    static let packs = [
        TinyASRFile(
            name: "he.tzf",
            sha256: "dcda824d137c690816796803af6dfccaab82beb3a1d9387e446803b12aa2d365",
            size: 37_799_563,
            languages: ["he"]
        ),
        TinyASRFile(
            name: "en-ru-uk.tzf",
            sha256: "5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53",
            size: 33_400_935,
            languages: ["en"]
        ),
    ]
    /// Silero VAD: finds the speech.
    static let vad = TinyASRFile(
        name: "silero_vad.onnx",
        sha256: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13",
        size: 1_936_861
    )
    /// tinylid: tells which language is spoken.
    static let detector = TinyASRFile(
        name: "tinylid.bin",
        sha256: "3c5a84e8ef21c8245f07a9fe1f3ea2c0bf1366b2a2db7ecc26668d491ecf8e79",
        size: 3_878_012,
        isOnHuggingFace: false
    )
    static let all = packs + [vad, detector]

    /// Where to download it, tried in order. Hugging Face comes first: it is
    /// meant for files this size, while GitHub limits downloads per network
    /// and then answers 429. The checksum holds for both.
    var urls: [URL] {
        let huggingFace = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239/models/\(name).gz"
        let gitHub = "https://raw.githubusercontent.com/dkaraush/tinyasr/\(Self.revision)/models/\(name).gz"
        return (isOnHuggingFace ? [huggingFace, gitHub] : [gitHub]).map { URL(string: $0)! }
    }

    /// Where the unpacked files live. The revision is in the path, so a newer
    /// library never reads files made for an older one.
    static var directory: URL {
        Paths.appSupport.appendingPathComponent("models/tinyasr/\(revision.prefix(7))", isDirectory: true)
    }

    func location(in directory: URL) -> URL { directory.appendingPathComponent(name) }

    func isPresent(in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: location(in: directory).path)
    }

    /// Checks `archive` against the pinned checksum and unpacks it into
    /// `directory`. The file appears there only once it is complete.
    func install(_ archive: URL, in directory: URL) throws {
        guard try Self.checksum(of: archive) == sha256 else { throw TinyASRFileError.checksum(name) }
        let partial = directory.appendingPathComponent(".\(name).\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: partial) }
        guard cgunzip_file(archive.path, partial.path) == 0 else { throw TinyASRFileError.unpack(name) }
        // Replaces a copy another Parrot finished in the meantime.
        guard rename(partial.path, location(in: directory).path) == 0 else { throw TinyASRFileError.unpack(name) }
    }

    static func checksum(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try handle.read(upToCount: 1 << 20), !data.isEmpty {
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Fetches a URL into a temporary file the caller deletes, reporting the
    /// bytes received so far.
    typealias Download = (URL, @escaping @Sendable (Int64) -> Void) async throws -> URL

    /// Downloads and installs whichever of `files` are missing. `progress`
    /// gets the fraction done over all of them, 0 to 1. After a file fails
    /// everywhere, tries again after each of `pauses`, in seconds. Files already
    /// installed stay when a later one fails, so a retry picks up from there.
    static func fetchMissing(
        _ files: [TinyASRFile] = all,
        in directory: URL = directory,
        progress: (@Sendable (Double) -> Void)? = nil,
        pauses: [Double] = [3, 10, 30],
        download: Download = FileDownload.run
    ) async throws {
        let missing = files.filter { !$0.isPresent(in: directory) }
        guard !missing.isEmpty else { return }
        try Paths.prepareDirectory(Paths.appSupport)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let total = Double(missing.reduce(0) { $0 + $1.size })
        var done = 0.0
        for file in missing {
            try Task.checkCancellation()
            let before = done
            try await file.fetch(into: directory, pauses: pauses, download: download) { bytes in
                progress?(min(1, (before + Double(bytes)) / total))
            }
            done += Double(file.size)
            progress?(min(1, done / total))
        }
    }

    /// Installs the file from the first of `urls` that delivers it intact.
    private func fetch(
        into directory: URL,
        pauses: [Double],
        download: Download,
        onBytes: @escaping @Sendable (Int64) -> Void
    ) async throws {
        var failure: Error = TinyASRFileError.http(0)
        for pause in [0] + pauses {
            if pause > 0 { try await Task.sleep(nanoseconds: UInt64(pause * 1_000_000_000)) }
            for url in urls {
                do {
                    let archive = try await download(url, onBytes)
                    defer { try? FileManager.default.removeItem(at: archive) }
                    try install(archive, in: directory)
                    return
                } catch {
                    try Task.checkCancellation()
                    Log.warning("\(name) from \(url.host ?? "?"): \(error)")
                    failure = error
                }
            }
        }
        throw failure
    }
}

enum TinyASRFileError: Error, Equatable, CustomStringConvertible {
    case http(Int)
    case checksum(String)
    case unpack(String)

    var description: String {
        switch self {
        case .http(let status): return "the download server answered \(status)"
        case .checksum(let name): return "\(name) arrived damaged"
        case .unpack(let name): return "couldn't unpack \(name)"
        }
    }
}

/// One download to a temporary file, reporting bytes as they arrive, which
/// URLSession's async `download(from:)` does not. Stops when its task is
/// cancelled.
private final class FileDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onBytes: @Sendable (Int64) -> Void
    // Both are written only on the session's serial delegate queue, after
    // `continuation` is set and before the task resumes.
    private var continuation: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    private init(onBytes: @escaping @Sendable (Int64) -> Void) {
        self.onBytes = onBytes
    }

    /// Returns a file the caller deletes.
    static func run(_ url: URL, onBytes: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let delegate = FileDownload(onBytes: onBytes)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        // Lets go of the delegate once the task is over.
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.continuation = continuation
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            result = .failure(TinyASRFileError.http(status))
            return
        }
        // `location` is deleted when this returns.
        let kept = FileManager.default.temporaryDirectory.appendingPathComponent("parrot-\(UUID().uuidString).gz")
        result = Result {
            try FileManager.default.moveItem(at: location, to: kept)
            return kept
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
        } else {
            continuation?.resume(with: result ?? .failure(TinyASRFileError.http(0)))
        }
        continuation = nil
    }
}

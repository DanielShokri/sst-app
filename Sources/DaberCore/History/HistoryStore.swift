import Foundation

/// The latest dictations, newest first, kept in `Paths.historyFile` on this
/// Mac only (ADR-006). The file is owner-only and never logged.
@MainActor
final class HistoryStore: ObservableObject {
    struct Entry: Codable, Equatable, Identifiable {
        var id = UUID()
        var date: Date
        var text: String
    }

    /// Older dictations are dropped.
    static let limit = 200

    @Published private(set) var entries: [Entry] = []
    private let file: URL

    init(file: URL = Paths.historyFile) {
        self.file = file
        guard Paths.fileType(file.path) != nil else { return }
        do {
            entries = try Self.decoder.decode([Entry].self, from: Data(contentsOf: file))
        } catch {
            // Not the error itself: a decoding error can quote the file.
            Log.warning("couldn't read \(file.path); starting a new history")
        }
    }

    func add(_ text: String, at date: Date = Date()) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        entries = Array(([Entry(date: date, text: text)] + entries).prefix(Self.limit))
        save()
    }

    func delete(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    /// Without entries there is no file.
    private func save() {
        do {
            if entries.isEmpty {
                if Paths.fileType(file.path) != nil { try FileManager.default.removeItem(at: file) }
                return
            }
            try Paths.prepareDirectory(file.deletingLastPathComponent())
            let data = try Self.encoder.encode(entries)
            // Written beside the file while private, then swapped in: an
            // atomic Data.write would be readable by others for a moment.
            let next = file.appendingPathExtension("new")
            try Paths.preparePrivateFile(next)
            try data.write(to: next)
            guard rename(next.path, file.path) == 0 else { throw POSIXError(.init(rawValue: errno) ?? .EIO) }
        } catch {
            Log.warning("couldn't save the history: \(error.localizedDescription)")
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

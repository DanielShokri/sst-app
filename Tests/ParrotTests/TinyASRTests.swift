import CryptoKit
import XCTest
@testable import ParrotCore
import TinyASR

final class TinyASRTests: XCTestCase {
    private var dir: URL!
    private var model: TranscriptionModel { ModelRegistry.find("tinyasr-he-en")! }

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("parrot-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: - Registry

    func testItIsTheRecommendedModel() {
        XCTAssertEqual(ModelRegistry.recommended()?.id, "tinyasr-he-en")
        XCTAssertEqual(ModelRegistry.shared.filter(\.recommended).count, 1)
        XCTAssertTrue(model.makeTranscriber() is TinyASRTranscriber)
        XCTAssertTrue(ModelRegistry.find("whisper-small")!.makeTranscriber() is WhisperKitTranscriber)
    }

    func testEveryLanguageHasOnePackAndTheSizeIsTheDownload() {
        XCTAssertEqual(TinyASRFile.packs.flatMap(\.languages).sorted(), model.languages.sorted())
        let megabytes = Double(TinyASRFile.all.reduce(0) { $0 + $1.size }) / 1_000_000
        XCTAssertEqual(Double(model.sizeMB), megabytes, accuracy: 0.5)
    }

    // MARK: - Language

    private func plan(_ setting: String?, _ spoken: [String]) -> TinyASRTranscriber.Plan {
        TinyASRTranscriber.plan(for: TranscriptionContext(language: setting, spokenLanguages: spoken), model: model)
    }

    func testAnUnsetLanguagesListLetsBothCompete() {
        // Even on a Mac set to English only.
        XCTAssertEqual(plan(nil, []), .detect(["he", "en"]))
    }

    func testTheUsersListNarrowsDetection() {
        XCTAssertEqual(plan(nil, ["en", "he", "fr"]), .detect(["en", "he"]))
        XCTAssertEqual(plan(nil, ["he"]), .fixed("he"))
        XCTAssertEqual(plan(nil, ["fr"]), .detect(["he", "en"]))
    }

    func testTheLanguageSettingWins() {
        XCTAssertEqual(plan("he", ["en"]), .fixed("he"))
        XCTAssertEqual(plan("fr", []), .detect(["he", "en"]))
    }

    // MARK: - Words

    func testWordsJoinWithSpacesUnlessTheyContinue() throws {
        let words = try TinyASRWord.decode(#"[{"text":"Hello","start":0,"end":1},{"text":"-there","start":1,"end":2,"join":true},{"text":"שלום.","start":2,"end":3}]"#)
        XCTAssertEqual(TinyASRWord.text(words), "Hello-there שלום.")
        XCTAssertEqual(TinyASRWord.text([]), "")
    }

    // MARK: - Files

    /// "hello\n", gzipped.
    private let gzipped = Data(base64Encoded: "H4sIAAAAAAAAA8tIzcnJ5wIAIDA6NgYAAAA=")!

    private func file(sha256: String) -> TinyASRFile {
        TinyASRFile(name: "hello", sha256: sha256, size: gzipped.count)
    }

    func testInstallUnpacksACheckedArchive() throws {
        let archive = dir.appendingPathComponent("a.gz")
        try gzipped.write(to: archive)
        let sum = SHA256.hash(data: gzipped).map { String(format: "%02x", $0) }.joined()
        let file = file(sha256: sum)

        XCTAssertFalse(file.isPresent(in: dir))
        try file.install(archive, in: dir)
        XCTAssertEqual(try String(contentsOf: file.location(in: dir), encoding: .utf8), "hello\n")
    }

    func testADamagedArchiveLeavesNothingBehind() throws {
        let archive = dir.appendingPathComponent("a.gz")
        try gzipped.write(to: archive)
        XCTAssertThrowsError(try file(sha256: "00").install(archive, in: dir)) {
            XCTAssertEqual($0 as? TinyASRFileError, .checksum("hello"))
        }

        // The right checksum over a truncated archive: unpacking catches it.
        let truncated = gzipped.prefix(gzipped.count - 6)
        try truncated.write(to: archive)
        let sum = SHA256.hash(data: truncated).map { String(format: "%02x", $0) }.joined()
        XCTAssertThrowsError(try file(sha256: sum).install(archive, in: dir)) {
            XCTAssertEqual($0 as? TinyASRFileError, .unpack("hello"))
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["a.gz"])
    }

    func testAFailedOrDamagedDownloadFallsBackToTheNextSource() async throws {
        let sum = SHA256.hash(data: gzipped).map { String(format: "%02x", $0) }.joined()
        let file = file(sha256: sum)
        let good = gzipped
        let scratch = dir.appendingPathComponent("downloads")
        let target = dir.appendingPathComponent("installed")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        XCTAssertEqual(file.urls.count, 2)

        func write(_ data: Data) throws -> URL {
            let url = scratch.appendingPathComponent(UUID().uuidString)
            try data.write(to: url)
            return url
        }
        for firstFails in [true, false] {
            try? FileManager.default.removeItem(at: target)
            var asked: [URL] = []
            try await TinyASRFile.fetchMissing([file], in: target) { url, _ in
                asked.append(url)
                if asked.count > 1 { return try write(good) }
                if firstFails { throw TinyASRFileError.http(429) }
                return try write(Data("not the file".utf8))
            }
            XCTAssertEqual(asked, Array(file.urls.prefix(2)))
            XCTAssertTrue(file.isPresent(in: target))
        }

        // Both sources fail, once per try.
        try FileManager.default.removeItem(at: target)
        var tries = 0
        do {
            try await TinyASRFile.fetchMissing([file], in: target, pauses: [0.01]) { _, _ in
                tries += 1
                throw TinyASRFileError.http(429)
            }
            XCTFail("expected the download to fail")
        } catch {
            XCTAssertEqual(error as? TinyASRFileError, .http(429))
        }
        XCTAssertEqual(tries, 4)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: scratch.path), [])
    }

    // MARK: - The real thing

    /// Downloads the models (77 MB) and transcribes a recording in each
    /// language, letting it hear which is which. Runs where PARROT_TEST_MODELS
    /// is set, as in CI.
    func testTranscribesHebrewAndEnglish() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PARROT_TEST_MODELS"] != nil, "set PARROT_TEST_MODELS=1 to download the models")
        let transcriber = TinyASRTranscriber(model: model)
        try await transcriber.warmUp()
        XCTAssertTrue(TinyASRTranscriber.isCached())

        let hebrew = try await transcriber.transcribe(samples("hebrew"), context: TranscriptionContext())
        XCTAssertEqual(hebrew.timings?.language, "he")
        XCTAssertTrue(hebrew.text.contains("תקשורת המונים"), hebrew.text)

        let english = try await transcriber.transcribe(samples("english"), context: TranscriptionContext())
        XCTAssertEqual(english.timings?.language, "en")
        XCTAssertTrue(english.text.contains("adoption plan for their baby"), english.text)

        let silence = try await transcriber.transcribe([Float](repeating: 0, count: 16_000), context: TranscriptionContext())
        XCTAssertEqual(silence.text, "")
        await transcriber.unload()
    }

    /// A fixture's samples: 16 kHz mono, 16-bit, after a 44-byte header.
    private func samples(_ name: String) throws -> [Float] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Fixtures/\(name).wav")
        return try Data(contentsOf: url).dropFirst(44).withUnsafeBytes { raw in
            (0..<raw.count / 2).map { Float(Int16(littleEndian: raw.loadUnaligned(fromByteOffset: $0 * 2, as: Int16.self))) / 32768 }
        }
    }
}

import XCTest
@testable import DaberCore

final class PathsTests: XCTestCase {
    func testFilesLiveUnderTheirDirectories() {
        XCTAssertEqual(Paths.settingsFile.deletingLastPathComponent().path, Paths.config.path)
        XCTAssertEqual(Paths.dictionaryFile.deletingLastPathComponent().path, Paths.config.path)
        XCTAssertEqual(Paths.dictionaryFile.lastPathComponent, "dictionary")
        XCTAssertEqual(Paths.legacyDictionaryFile.deletingLastPathComponent().path, Paths.config.path)
        XCTAssertEqual(Paths.daemonOutLog.deletingLastPathComponent().path, Paths.logs.path)
        XCTAssertEqual(Paths.daemonErrLog.deletingLastPathComponent().path, Paths.logs.path)
        XCTAssertEqual(Paths.dumpWav.deletingLastPathComponent().path, Paths.caches.path)
    }

    func testNothingLivesInTmpOrDocuments() {
        let all = [
            Paths.config, Paths.appSupport, Paths.logs, Paths.caches, Paths.settingsFile, Paths.dictionaryFile,
            Paths.legacyDictionaryFile, Paths.daemonOutLog, Paths.daemonErrLog, Paths.dumpWav,
        ]
        for url in all {
            XCTAssertFalse(url.path.hasPrefix("/tmp"), url.path)
            XCTAssertFalse(url.path.hasPrefix(Paths.documents.path), url.path)
        }
    }

    // MARK: - From Parrot

    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func moveFromParrot(in dir: URL) {
        Paths.moveFromParrot(
            config: (dir.appendingPathComponent("config/parrot"), dir.appendingPathComponent("config/daber")),
            appSupport: (dir.appendingPathComponent("support/parrot"), dir.appendingPathComponent("support/daber"))
        )
    }

    func testTakesOverParrotsFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("daber-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try write("{}", dir.appendingPathComponent("config/parrot/settings.json"))
        try write("model", dir.appendingPathComponent("support/parrot/models/tinyasr/abc/he.tzf"))

        moveFromParrot(in: dir)
        moveFromParrot(in: dir)

        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("config/daber/settings.json"), encoding: .utf8), "{}")
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("support/daber/models/tinyasr/abc/he.tzf"), encoding: .utf8), "model")
        XCTAssertNil(Paths.fileType(dir.appendingPathComponent("config/parrot").path))
        XCTAssertNil(Paths.fileType(dir.appendingPathComponent("support/parrot").path))
    }

    func testNeverReplacesDabersOwnFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("daber-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try write("old", dir.appendingPathComponent("config/parrot/settings.json"))
        try write("new", dir.appendingPathComponent("config/daber/settings.json"))
        try write("model", dir.appendingPathComponent("support/parrot/models/tinyasr/abc/he.tzf"))

        moveFromParrot(in: dir)

        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("config/daber/settings.json"), encoding: .utf8), "new")
        XCTAssertEqual(try String(contentsOf: dir.appendingPathComponent("config/parrot/settings.json"), encoding: .utf8), "old")
    }

    func testLeavesTheOtherParrotAppAlone() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("daber-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        try write("{}", dir.appendingPathComponent("config/parrot/settings.json"))
        try write("whisper", dir.appendingPathComponent("support/parrot/models/argmaxinc/model"))

        moveFromParrot(in: dir)

        XCTAssertNotNil(Paths.fileType(dir.appendingPathComponent("config/parrot/settings.json").path))
        XCTAssertNil(Paths.fileType(dir.appendingPathComponent("config/daber").path))
    }
}

import XCTest
@testable import DaberCore

@MainActor
final class HistoryTests: XCTestCase {
    private var dir: URL!
    private var file: URL { dir.appendingPathComponent("daber/history.json") }

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("daber-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    func testNewestFirstAndKeptAcrossLaunches() {
        let history = HistoryStore(file: file)
        history.add("first", at: Date(timeIntervalSince1970: 1000))
        history.add(" שלום עולם\n", at: Date(timeIntervalSince1970: 2000))
        XCTAssertEqual(history.entries.map(\.text), ["שלום עולם", "first"])
        XCTAssertEqual(HistoryStore(file: file).entries, history.entries)
    }

    func testDropsTheOldest() {
        let history = HistoryStore(file: file)
        for i in 0...HistoryStore.limit { history.add("\(i)") }
        XCTAssertEqual(history.entries.count, HistoryStore.limit)
        XCTAssertEqual(history.entries.first?.text, "\(HistoryStore.limit)")
        XCTAssertEqual(history.entries.last?.text, "1")
    }

    func testIgnoresEmptyText() {
        let history = HistoryStore(file: file)
        history.add(" \n")
        XCTAssertTrue(history.entries.isEmpty)
        XCTAssertNil(Paths.fileType(file.path))
    }

    func testDeleteAndClearReachTheDisk() {
        let history = HistoryStore(file: file)
        history.add("keep")
        history.add("delete")
        history.delete(history.entries[0])
        XCTAssertEqual(HistoryStore(file: file).entries.map(\.text), ["keep"])
        history.clear()
        XCTAssertNil(Paths.fileType(file.path), "nothing is left on disk")
    }

    func testFileIsOwnerOnly() throws {
        let history = HistoryStore(file: file)
        history.add("one")
        history.add("two")
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: file.deletingLastPathComponent().path), ["history.json"])
    }

    func testUnreadableFileStartsANewHistory() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: file)
        let history = HistoryStore(file: file)
        XCTAssertTrue(history.entries.isEmpty)
        history.add("new")
        XCTAssertEqual(HistoryStore(file: file).entries.map(\.text), ["new"])
    }

    func testReadingDirection() {
        XCTAssertTrue(SpokenLanguage.isRightToLeft("שלום, how are you"))
        XCTAssertTrue(SpokenLanguage.isRightToLeft("3 תפוחים"))
        XCTAssertFalse(SpokenLanguage.isRightToLeft("Say שלום"))
        XCTAssertFalse(SpokenLanguage.isRightToLeft("123"))
    }

    func testDefaults() throws {
        let settings = try JSONDecoder().decode(Settings.self, from: Data(#"{"history": {}, "delivery": {}}"#.utf8))
        XCTAssertTrue(settings.history.enabled)
        XCTAssertFalse(settings.delivery.copyToClipboard)
    }
}

import XCTest
@testable import ParrotCore

final class SettingsTests: XCTestCase {
    private func decode(_ json: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    func testEmptyObjectDecodesToDefaults() throws {
        XCTAssertEqual(try decode("{}"), Settings())
    }

    func testPartialObjectDecodesMissingKeysToDefaults() throws {
        XCTAssertEqual(try decode(#"{"hotkey": {}, "stats": {}}"#), Settings())
    }

    func testUnknownKeysAreIgnored() throws {
        XCTAssertEqual(try decode(#"{"fromTheFuture": 1}"#), Settings())
    }

    func testRoundTrips() throws {
        let data = try JSONEncoder().encode(Settings())
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: data), Settings())
    }
}

final class SettingsFieldTests: XCTestCase {
    private func decode(_ json: String) throws -> Settings {
        try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
    }

    func testHotkeyDecodesByName() throws {
        XCTAssertEqual(try decode(#"{"hotkey": {"key": "right-option"}}"#).hotkey.key, .modifier(.rightOption))
    }

    func testUnknownHotkeyFallsBackToFn() throws {
        XCTAssertEqual(try decode(#"{"hotkey": {"key": "caps-lock"}}"#).hotkey.key, .modifier(.fn))
    }

    func testHotkeyCombinationsDecodeAndSaveByName() throws {
        let settings = try decode(#"{"hotkey": {"key": "control+option+space"}}"#)
        XCTAssertEqual(settings.hotkey.key, .shortcut(KeyShortcut(keycode: 49, modifiers: [.control, .option])))
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)), settings)
    }

    /// A file saved while there were other models and a list of languages.
    func testSettingsOfOlderVersionsLoad() throws {
        let old = #"{"model": {"id": "whisper-small"}, "language": {"spoken": ["en", "he"]}, "hotkey": {"key": "right-option"}}"#
        XCTAssertNil(try decode(old).language.code)
        XCTAssertEqual(try decode(old).hotkey.key, .modifier(.rightOption))
        XCTAssertEqual(try decode(#"{"language": {"spoken": ["he", "fr"]}}"#).language.code, "he")
        XCTAssertNil(try decode(#"{"language": {"spoken": ["fr"]}}"#).language.code)
        XCTAssertEqual(try decode(#"{"language": {"code": "en", "spoken": ["he"]}}"#).language.code, "en")
    }

    func testHotkeyModeDecodesAndDefaultsToTap() throws {
        XCTAssertEqual(try decode(#"{"hotkey": {"key": "fn"}}"#).hotkey.mode, .tap)
        XCTAssertEqual(try decode(#"{"hotkey": {"mode": "hold"}}"#).hotkey.mode, .hold)
        XCTAssertEqual(try decode(#"{"hotkey": {"mode": "bogus"}}"#).hotkey.mode, .tap)
    }

    func testCleanupDecodesAndDefaultsToFull() throws {
        XCTAssertEqual(try decode("{}").cleanup.mode, .full)
        XCTAssertEqual(try decode(#"{"cleanup": {"mode": "off"}}"#).cleanup.mode, .off)
        XCTAssertEqual(try decode(#"{"cleanup": {"mode": "bogus"}}"#).cleanup.mode, .full)
    }

    func testDictionaryExamplesDecodeAndDefaultToEmpty() throws {
        XCTAssertEqual(try decode("{}").dictionary.examples, [:])
        XCTAssertEqual(try decode(#"{"dictionary": {}}"#).dictionary.examples, [:])
        let settings = try decode(#"{"dictionary": {"examples": {"en": "One sentence.", "pt-BR": "Uma frase."}}}"#)
        XCTAssertEqual(settings.dictionary.examples, ["en": "One sentence.", "pt-BR": "Uma frase."])
    }
}

@MainActor
final class SettingsStoreTests: XCTestCase {
    private var dir: URL!
    private var logged: [String] = []

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("parrot-settings-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        logged = []
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func store(_ file: URL? = nil) -> SettingsStore {
        SettingsStore(file: file ?? dir.appendingPathComponent("settings.json")) { [weak self] in self?.logged.append($0) }
    }

    private func put(_ json: String, _ name: String = "settings.json") throws {
        try Data(json.utf8).write(to: dir.appendingPathComponent(name))
    }

    func testMissingFileLoadsDefaults() {
        XCTAssertEqual(store().current, Settings())
        XCTAssertTrue(logged.isEmpty)
    }

    func testLoadsExistingFile() throws {
        try put(#"{"hotkey": {"key": "left-command"}}"#)
        XCTAssertEqual(store().current.hotkey.key, .modifier(.leftCommand))
    }

    func testWriteRoundTripsAndNotifies() throws {
        let s = store()
        var seen: [(Settings, Settings)] = []
        s.observe { seen.append(($0, $1)) }
        s.update { $0.hotkey.key = .modifier(.rightShift) }
        XCTAssertEqual(seen.count, 1)
        XCTAssertEqual(seen.first?.1.hotkey.key, .modifier(.rightShift))
        XCTAssertEqual(store().current.hotkey.key, .modifier(.rightShift))
        let mode = try FileManager.default.attributesOfItem(atPath: s.file.path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600)
    }

    func testUnchangedWriteDoesNotNotify() {
        let s = store()
        var count = 0
        s.observe { _, _ in count += 1 }
        s.write(Settings())
        XCTAssertEqual(count, 0)
    }

    func testMalformedEditKeepsLastGoodAndLogsOnce() throws {
        try put(#"{"hotkey": {"key": "right-option"}}"#)
        let s = store()
        try put(#"{"hotkey": "#)
        s.reload()
        s.reload()
        XCTAssertEqual(s.current.hotkey.key, .modifier(.rightOption))
        XCTAssertEqual(logged.count, 1)
        try put(#"{"hotkey": {"key": "left-option"}}"#)
        s.reload()
        XCTAssertEqual(s.current.hotkey.key, .modifier(.leftOption))
    }

    func testHandEditNotifiesObservers() throws {
        let s = store()
        var latest: Settings?
        s.observe { _, new in latest = new }
        try put(#"{"language": {"code": "es"}}"#)
        s.reload()
        XCTAssertEqual(latest?.language.code, "es")
    }

    func testWriteKeepsASymlinkedFile() throws {
        let target = dir.appendingPathComponent("dotfiles-settings.json")
        try put("{}", "dotfiles-settings.json")
        let link = dir.appendingPathComponent("settings.json")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let s = store(link)
        s.update { $0.hotkey.key = .modifier(.rightCommand) }
        XCTAssertEqual(Paths.fileType(link.path), .typeSymbolicLink)
        let saved = try JSONDecoder().decode(Settings.self, from: Data(contentsOf: target))
        XCTAssertEqual(saved.hotkey.key, .modifier(.rightCommand))
    }
}

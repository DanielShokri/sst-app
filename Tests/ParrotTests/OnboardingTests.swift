import XCTest
@testable import ParrotCore

final class OnboardingTests: XCTestCase {
    private let granted = PermissionState(accessibility: true, microphone: .granted)
    private let missing = PermissionState(accessibility: false, microphone: .notDetermined)

    func testShowsOnceToEveryoneThenOnlyWhileAGrantIsMissing() {
        XCTAssertTrue(Onboarding.showsWindow(isApp: true, completed: false, state: granted))
        XCTAssertTrue(Onboarding.showsWindow(isApp: true, completed: false, state: missing))
        XCTAssertTrue(Onboarding.showsWindow(isApp: true, completed: true, state: missing))
        XCTAssertFalse(Onboarding.showsWindow(isApp: true, completed: true, state: granted))
    }

    func testForegroundRunShowsNoWindow() {
        XCTAssertFalse(Onboarding.showsWindow(isApp: false, completed: false, state: missing))
    }

    func testOlderSettingsFilesHaveNotOnboarded() throws {
        let settings = try JSONDecoder().decode(Settings.self, from: Data(#"{"hotkey":{"key":"fn"}}"#.utf8))
        XCTAssertFalse(settings.onboarding.completed)
    }

    func testGetStartedSavesTheChoices() {
        let hotkey = Hotkey(name: "control+option+space")!
        var next = Onboarding.apply(hotkey: hotkey, language: "he", to: Settings())
        XCTAssertEqual(next.hotkey.key, hotkey)
        XCTAssertEqual(next.language.code, "he")
        XCTAssertTrue(next.onboarding.completed)

        next = Onboarding.apply(hotkey: hotkey, language: nil, to: next)
        XCTAssertNil(next.language.code)
    }
}

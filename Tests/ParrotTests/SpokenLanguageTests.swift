import XCTest
@testable import ParrotCore

final class SpokenLanguageTests: XCTestCase {
    func testOnlyTheModelsLanguagesAreUsable() {
        XCTAssertEqual(SpokenLanguage.usable("he"), "he")
        XCTAssertEqual(SpokenLanguage.usable("EN"), "en")
        XCTAssertNil(SpokenLanguage.usable("pt"))
        XCTAssertNil(SpokenLanguage.usable(""))
        XCTAssertNil(SpokenLanguage.usable(nil))
    }

    func testDisplayNameIsLocalized() {
        XCTAssertEqual(SpokenLanguage.displayName("he", locale: Locale(identifier: "en_US")), "Hebrew")
        XCTAssertEqual(SpokenLanguage.displayName("he", locale: Locale(identifier: "he_IL")), "עברית")
    }
}

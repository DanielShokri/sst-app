import XCTest
@testable import ParrotCore

final class StartupTests: XCTestCase {
    private struct Boom: Error {}

    func testUserActionFailuresArePermanent() {
        XCTAssertTrue(StartupFailure.microphoneDenied.isPermanent)
    }

    func testRetryableFailuresAreNotPermanent() {
        XCTAssertFalse(StartupFailure.checksFailed.isPermanent)
        XCTAssertFalse(StartupFailure.warmupFailed(Boom()).isPermanent)
        XCTAssertFalse(StartupFailure.hotkeyUnavailable(Boom()).isPermanent)
    }

    func testPermanentMessagesNameTheFixAndRestart() {
        let message = StartupFailure.microphoneDenied.message
        XCTAssertTrue(message.contains("\n  fix: "), message)
        XCTAssertTrue(message.contains("`open -a Parrot`"), message)
    }
}

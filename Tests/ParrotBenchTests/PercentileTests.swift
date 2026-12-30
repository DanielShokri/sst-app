import XCTest
@testable import parrot_bench

final class PercentileTests: XCTestCase {
    func testNearestRank() {
        let values = (1...10).map(Double.init).shuffled()
        XCTAssertEqual(Percentile.of(values, 50), 5)
        XCTAssertEqual(Percentile.of(values, 90), 9)
        XCTAssertEqual(Percentile.of(values, 100), 10)
        XCTAssertEqual(Percentile.of([7], 90), 7)
        XCTAssertEqual(Percentile.of([], 50), 0)
    }
}

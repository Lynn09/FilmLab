import XCTest
@testable import FilmLabCore
final class FramePacerTests: XCTestCase {
    func testThirtyFPSInputDoesNotAccidentallyBecomeFifteen() {
        var pacer = FramePacer()
        let count = (0..<90).filter { pacer.shouldRender(at: Double($0)/30) }.count
        XCTAssertGreaterThanOrEqual(count, 89)
    }
    func testSixtyFPSInputIsLimitedAndLongPauseDoesNotCreateBurst() {
        var pacer = FramePacer()
        let count = (0..<60).filter { pacer.shouldRender(at: Double($0)/60) }.count
        XCTAssertTrue((29...31).contains(count))
        XCTAssertTrue(pacer.shouldRender(at: 100))
        XCTAssertFalse(pacer.shouldRender(at: 100.001))
    }
}

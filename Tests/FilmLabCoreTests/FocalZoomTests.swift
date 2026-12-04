import CoreImage
import XCTest
@testable import FilmLabCore

final class FocalZoomTests: XCTestCase {
    func testClassicFocalsTranslateIntoCenteredAperturesWithoutClamping85mm() throws {
        let raw = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 3024, height: 4032))
        let base = try FilmGate.crop(raw, framing: .portrait).extent
        for mm in [28, 35, 50, 85] {
            let zoom = try XCTUnwrap(FocalZoom.factor(for: mm, base: 24))
            XCTAssertEqual(FocalZoom.clamp(zoom), zoom)
            let aperture = try FilmGate.crop(raw, zoom: zoom, framing: .portrait).extent
            XCTAssertEqual(aperture.width, base.width * 24 / Double(mm), accuracy: 3)
            XCTAssertEqual(aperture.midX, base.midX, accuracy: 1)
            XCTAssertEqual(aperture.midY, base.midY, accuracy: 1)
        }
        XCTAssertNil(FocalZoom.factor(for: 28, base: 30))
        XCTAssertNil(FocalZoom.factor(for: 85, base: 20))
        XCTAssertNil(FocalZoom.estimatedBase(horizontalFieldOfView: 0))
    }
}

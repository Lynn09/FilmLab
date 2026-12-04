import XCTest
@testable import FilmLabCore

final class FilmStripTests: XCTestCase {
    func testFramesOfTheSameFormatJoinOneStripInCaptureOrder() {
        let strips = FilmStripLayout.strips(for: [.film135, .sixSix, .film135, .sixSeven, .sixSix])
        XCTAssertEqual(strips.map(\.format), [.film135, .sixSix, .sixSeven])
        XCTAssertEqual(strips.map(\.indices), [[0, 2], [1, 4], [3]])
        XCTAssertTrue(FilmStripLayout.strips(for: []).isEmpty)
    }

    func test120StripsShareFilmWidthWhileAperturesKeepTheirRatios() {
        let formats: [FilmFormat] = [.film135, .sixFourFive, .sixSix, .sixSeven]
        let expected = [1.5, 4.0 / 3, 1, 7.0 / 6]
        for (format, ratio) in zip(formats, expected) {
            let geometry = FilmStripLayout.geometry(for: format)
            XCTAssertEqual(geometry.aperture.width / geometry.aperture.height, ratio, accuracy: 0.001)
            XCTAssertGreaterThan(geometry.height, geometry.aperture.height)
        }
        let half = FilmStripLayout.geometry(for: .sixFourFive)
        XCTAssertEqual(half.height - half.aperture.height, 22)
        XCTAssertEqual(FilmStripLayout.geometry(for: .sixSix).height,
                       FilmStripLayout.geometry(for: .sixSeven).height)
    }

    func testThumbnailApertureRemovesBakedRebateWithoutChangingThePhoto() {
        // 1500 x 1000 aperture, 25px sides and 200px ends, as ScanFrame produces.
        let crop = FilmStripLayout.aperture(in: CGSize(width: 1550, height: 1400), format: .film135)
        XCTAssertEqual(crop.minX, 25, accuracy: 1)
        XCTAssertEqual(crop.minY, 200, accuracy: 1)
        XCTAssertEqual(crop.width, 1500, accuracy: 1)
        XCTAssertEqual(crop.height, 1000, accuracy: 1)
    }

    func testStripEdgesFollowFilmWidth() {
        XCTAssertEqual(FilmStripLayout.geometry(for: .film135).height / 4, 35, accuracy: 0.001)
        XCTAssertEqual(FilmStripLayout.geometry(for: .sixSix).height / 4, 61.5, accuracy: 0.001)
        XCTAssertEqual(FilmStripLayout.geometry(for: .sixFourFive, framing: .portrait).height / 4, 61.5, accuracy: 0.001)
    }
}

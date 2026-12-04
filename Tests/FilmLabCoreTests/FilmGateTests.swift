import CoreImage
import XCTest
@testable import FilmLabCore

final class FilmGateTests: XCTestCase {
    func testZoomKeepsFilmGateCenteredAcrossFormatsAndOrientations() throws {
        for size in [CGSize(width: 4032, height: 3024), CGSize(width: 3024, height: 4032)] {
            let source = CIImage(color: .red).cropped(to: CGRect(origin: CGPoint(x: 41, y: 39), size: size))
            for format in FilmFormat.allCases {
                let full = try FilmGate.crop(source, format: format).extent
                for zoom in [1.0, 1.37, 2.0] {
                    let crop = try FilmGate.crop(source, format: format, zoom: zoom).extent
                    XCTAssertEqual(crop.midX, full.midX, accuracy: 1)
                    XCTAssertEqual(crop.midY, full.midY, accuracy: 1)
                    XCTAssertEqual(crop.width, full.width / zoom, accuracy: 7)
                    XCTAssertEqual(crop.width / crop.height, full.width / full.height, accuracy: 0.0001)
                }
            }
        }
    }

    func testCentersLandscape135CropInBothOrientations() throws {
        let portrait = CIImage(color: .red).cropped(to: CGRect(x: 10, y: 20, width: 3024, height: 4032))
        let landscape = CIImage(color: .red).cropped(to: CGRect(x: 10, y: 20, width: 4032, height: 3024))
        XCTAssertEqual(try FilmGate.crop(portrait).extent, CGRect(x: 10, y: 1028, width: 3024, height: 2016))
        XCTAssertEqual(try FilmGate.crop(landscape).extent, CGRect(x: 10, y: 188, width: 4032, height: 2688))
    }
    func test120FormatsUseTheirSelectedAperturesRegardlessOfPhoneOrientation() throws {
        let landscape = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 4032, height: 3024))
        let portrait = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: 3024, height: 4032))
        for (format, width, height) in [(FilmFormat.sixFourFive, 4, 3), (.sixSix, 1, 1), (.sixSeven, 7, 6)] {
            for source in [landscape, portrait] {
                let result = try FilmGate.crop(source, format: format).extent
                XCTAssertEqual(Int(result.width) * height, Int(result.height) * width)
                XCTAssertTrue(source.extent.contains(result))
            }
        }
    }
}

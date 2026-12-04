import XCTest
import CoreImage
@testable import FilmLabCore
final class ScanFrameTests: XCTestCase {
    func testShareApertureMatchesTheExactOriginalPixelsForEachFormat() throws {
        let expected: [(FilmFormat, Int, Int)] = [
            (.film135, 303, 202), (.sixFourFive, 404, 303),
            (.sixSix, 301, 301), (.sixSeven, 707, 606)
        ]
        for (format, landscapeWidth, landscapeHeight) in expected {
            for framing in [FilmFraming.landscape, .portrait] {
                let width = framing == .portrait ? landscapeHeight : landscapeWidth
                let height = framing == .portrait ? landscapeWidth : landscapeHeight
                let source = CIImage(color: .red).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
                let gate = try FilmGate.crop(source, format: format, framing: framing)
                XCTAssertEqual(gate.extent, source.extent)
                let scan = try ScanFrame.apply(to: gate, stock: "Gold 200", format: format)
                let aperture = try XCTUnwrap(ScanFrame.aperture(in: scan.extent.size, format: format, framing: framing))
                XCTAssertEqual(aperture.size, source.extent.size)
                XCTAssertEqual(aperture.midX, scan.extent.midX)
                XCTAssertEqual(aperture.midY, scan.extent.midY)
            }
        }
    }

    func testFrameAddsSpaceAroundPhotoWithoutCroppingAndUsesSelectedStock() throws {
        let source = CIImage(color: .red).cropped(to: CGRect(x: 20, y: 30, width: 300, height: 400))
        let output = try ScanFrame.apply(to: source, stock: "Gold 200")
        XCTAssertEqual(output.extent.width, 326)
        XCTAssertEqual(output.extent.height, 538)
        let ctx = CIContext(options: [.useSoftwareRenderer: true])
        var center = [UInt8](repeating: 0, count: 4)
        ctx.render(output, toBitmap: &center, rowBytes: 4, bounds: CGRect(x: 158, y: 260, width: 1, height: 1), format: .RGBA8, colorSpace: ColorRenderer.sRGB)
        XCTAssertGreaterThan(center[0], 240)
        XCTAssertLessThan(center[1], 10)
        let other = try ScanFrame.apply(to: source, stock: "C200")
        let a = ColorRenderer(), b = ColorRenderer()
        XCTAssertNotEqual(try a.jpeg(output, lut: nil, exposureEV: 0), try b.jpeg(other, lut: nil, exposureEV: 0))
    }

    func testLegacyBorderedJPEGStillRecoversItsOriginalAperture() throws {
        XCTAssertEqual(ScanFrame.aperture(in: CGSize(width: 1550, height: 1400), format: .film135),
                       CGRect(x: 25, y: 200, width: 1500, height: 1000))
    }
}

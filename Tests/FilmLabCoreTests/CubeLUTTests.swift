import XCTest
import CoreImage
@testable import FilmLabCore

final class CubeLUTTests: XCTestCase {
    let identity = """
    TITLE "Identity"
    LUT_3D_SIZE 2
    0 0 0
    1 0 0
    0 1 0
    1 1 0
    0 0 1
    1 0 1
    0 1 1
    1 1 1
    """
    func testParsesRedFastestCubeWithOpaqueAlpha() throws {
        let cube = try CubeLUT(text: identity)
        XCTAssertEqual(cube.dimension, 2)
        let floats = cube.rgba.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        XCTAssertEqual(Array(floats[4..<8]), [1, 0, 0, 1])
        XCTAssertEqual(floats.count, 32)
    }
    func testRejectsTruncatedCubeAndUnsupportedDomains() {
        XCTAssertThrowsError(try CubeLUT(text: identity + "\n1 1 1"))
        XCTAssertThrowsError(try CubeLUT(text: "LUT_3D_SIZE 2\n0 0 0"))
        XCTAssertThrowsError(try CubeLUT(text: "DOMAIN_MIN -1 0 0\n" + identity))
        XCTAssertThrowsError(try CubeLUT(text: identity.replacingOccurrences(of: "0 0 0", with: "nan 0 0")))
        XCTAssertThrowsError(try CubeLUT(text: "LUT_1D_SIZE 2\n" + identity))
    }
    func testIdentityLUTPreservesSRGBAndSamePipelineProducesRepeatableOutput() throws {
        let cube = try CubeLUT(text: identity)
        let renderer = ColorRenderer()
        let image = CIImage(color: CIColor(red: 0.3, green: 0.5, blue: 0.7)).cropped(to: CGRect(x: 0, y: 0, width: 2, height: 2))
        let original = try renderer.jpeg(image, lut: nil, exposureEV: 0)
        let mapped = try renderer.jpeg(image, lut: cube, exposureEV: 0)
        let ctx = CIContext()
        func pixel(_ data: Data) throws -> [UInt8] {
            var bytes = [UInt8](repeating: 0, count: 16)
            ctx.render(try XCTUnwrap(CIImage(data: data)), toBitmap: &bytes, rowBytes: 8, bounds: image.extent, format: .RGBA8, colorSpace: ColorRenderer.sRGB)
            return Array(bytes.prefix(3))
        }
        for (a, b) in zip(try pixel(original), try pixel(mapped)) { XCTAssertLessThanOrEqual(abs(Int(a)-Int(b)), 2) }
        XCTAssertEqual(mapped, try renderer.jpeg(image, lut: cube, exposureEV: 0))
    }
}

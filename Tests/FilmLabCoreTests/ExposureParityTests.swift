import CoreImage
import XCTest
@testable import FilmLabCore

final class ExposureParityTests: XCTestCase {
    func testPortraPreviewMatchesJPEGAcrossFilmExposures() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("iOS/FilmLabCamera/Resources/Portra 400.cube")
        let lut = try CubeLUT(text: String(contentsOf: url, encoding: .utf8))
        let renderer = ColorRenderer()
        let context = CIContext()
        let bounds = CGRect(x: 0, y: 0, width: 48, height: 32)
        func rgb(_ image: CIImage) -> [Int] {
            var pixel = [UInt8](repeating: 0, count: 4)
            context.render(image, toBitmap: &pixel, rowBytes: 4,
                           bounds: CGRect(x: 24, y: 16, width: 1, height: 1),
                           format: .RGBA8, colorSpace: ColorRenderer.sRGB)
            return pixel.prefix(3).map(Int.init)
        }
        for color in [CIColor(red: 0.18, green: 0.18, blue: 0.18), CIColor(red: 0.85, green: 0.85, blue: 0.85), CIColor(red: 0.65, green: 0.37, blue: 0.22)] {
            let source = CIImage(color: color).cropped(to: bounds)
            let tiff = try XCTUnwrap(context.tiffRepresentation(of: source, format: .RGBA16, colorSpace: ColorRenderer.sRGB))
            let original = try XCTUnwrap(CIImage(data: tiff))
            for ev in [-1.5, 0.0, 1.0] {
                let preview = rgb(CIImage(cgImage: try renderer.preview(source, lut: lut, exposureEV: ev)))
                let jpeg = try renderer.jpeg(original, lut: lut, exposureEV: ev)
                let saved = rgb(try XCTUnwrap(CIImage(data: jpeg)))
                for (live, print) in zip(preview, saved) {
                    XCTAssertLessThanOrEqual(abs(live - print), 3, "sRGB channel mismatch at EV \(ev)")
                }
            }
        }
    }
}

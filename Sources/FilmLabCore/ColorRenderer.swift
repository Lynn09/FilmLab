// SPDX-License-Identifier: GPL-3.0-only
import Foundation
import CoreImage

/// The same sRGB-to-sRGB transform is used for camera frames and full-size photographs.
public final class ColorRenderer: @unchecked Sendable {
    public static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
    private let context = CIContext(options: [.cacheIntermediates: false])
    public init() {}

    public func image(_ source: CIImage, lut: CubeLUT?, exposureEV: Double, frameStock: String? = nil, frameNumber: Int = 1, format: FilmFormat = .film135) throws -> CIImage {
        guard exposureEV.isFinite else { throw RecipeError.nonFiniteExposure }
        let exposed = source.applyingFilter("CIExposureAdjust", parameters: ["inputEV": exposureEV])
        guard let lut else { return try frameStock.map { try ScanFrame.apply(to: exposed, stock: $0, number: frameNumber, format: format) } ?? exposed }
        guard let filter = CIFilter(name: "CIColorCubeWithColorSpace", parameters: [
            kCIInputImageKey: exposed, "inputCubeDimension": lut.dimension,
            "inputCubeData": lut.rgba, "inputColorSpace": Self.sRGB
        ]), let output = filter.outputImage else { throw CubeError.invalid("无法创建色彩渲染器") }
        return try frameStock.map { try ScanFrame.apply(to: output, stock: $0, number: frameNumber, format: format) } ?? output
    }
    public func preview(_ source: CIImage, lut: CubeLUT?, exposureEV: Double, frameStock: String? = nil, frameNumber: Int = 1, format: FilmFormat = .film135) throws -> CGImage {
        let output = try image(source, lut: lut, exposureEV: exposureEV, frameStock: frameStock, frameNumber: frameNumber, format: format)
        guard let cg = context.createCGImage(output, from: output.extent, format: .RGBA8, colorSpace: Self.sRGB) else { throw CubeError.invalid("预览渲染失败") }
        return cg
    }
    public func jpeg(_ source: CIImage, lut: CubeLUT?, exposureEV: Double, frameStock: String? = nil, frameNumber: Int = 1, format: FilmFormat = .film135) throws -> Data {
        let output = try image(source, lut: lut, exposureEV: exposureEV, frameStock: frameStock, frameNumber: frameNumber, format: format)
        guard let data = context.jpegRepresentation(of: output, colorSpace: Self.sRGB, options: [:]) else { throw CubeError.invalid("照片编码失败") }
        return data
    }
}

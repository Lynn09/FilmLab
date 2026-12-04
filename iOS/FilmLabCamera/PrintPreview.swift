// SPDX-License-Identifier: GPL-3.0-only
import CoreImage
import FilmLabCore
import Foundation

/// Serial preview work keeps decoding off the UI thread and reuses one developed source.
actor PrintPreview {
    private var photoID: UUID?
    private var developed: CIImage?
    private let renderer = ColorRenderer()
    private let context = CIContext(options: [.cacheIntermediates: false])

    func render(photo: FilmPhoto, original: URL, ev: Double) throws -> CGImage {
        try Task.checkCancellation()
        guard let recipe = photo.recipe, let source = photo.source,
              ev.isFinite, (-1...1).contains(ev) else {
            throw CubeError.invalid("缺少印相参数")
        }
        if photoID != photo.id {
            let data = try Data(contentsOf: original)
            guard var image = source.develop(data, filmEV: recipe.filmEV, previewSize: 1024 * (photo.captureZoom ?? 1)) else {
                throw CubeError.invalid("无法显影原片")
            }
            image = try FilmGate.crop(image, format: recipe.format, zoom: photo.captureZoom ?? 1, framing: photo.framing)
            let scale = min(1, 1024 / max(image.extent.width, image.extent.height))
            let cropped = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            let linearSpace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
            guard let pixels = context.createCGImage(cropped, from: cropped.extent,
                                                     format: .RGBAh, colorSpace: linearSpace) else {
                throw CubeError.invalid("无法生成原片预览")
            }
            // Materialize the lazy RAW graph once, retaining floating-point highlight data.
            developed = CIImage(cgImage: pixels)
            photoID = photo.id
        }
        try Task.checkCancellation()
        guard let developed else { throw CubeError.invalid("原片预览尚未就绪") }
        let lut = try recipe.lut(at: ev)
        let image = try renderer.preview(developed, lut: lut,
                                         exposureEV: source == .raw ? 0 : recipe.filmEV,
                                         frameStock: recipe.frameStock,
                                         frameNumber: recipe.frameNumber, format: recipe.format)
        try Task.checkCancellation()
        return image
    }
}

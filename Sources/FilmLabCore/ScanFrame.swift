// SPDX-License-Identifier: GPL-3.0-only
import CoreImage
import CoreText
import Foundation

/// Procedural film rebate. Kept outside the image aperture.
public enum ScanFrame {
    // NSCache synchronizes its own access; wrapper carries that guarantee.
    private final class Storage: @unchecked Sendable {
        let images = NSCache<NSString, CIImage>()
        init() { images.countLimit = 8 }
    }
    private static let storage = Storage()

    public static func aperture(in size: CGSize, format: FilmFormat, framing: FilmFraming = .landscape) -> CGRect? {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return nil }
        let (w, h) = format.ratio(for: framing)
        let mm = FilmStripLayout.pixelsPerMillimeter(CGSize(width: w, height: h), format: format)
        for (sidePerUnit, endPerUnit) in [(mm, mm * FilmStripLayout.edgeMillimeters(for: format)),
                                         (min(w, h) * 0.025, min(w, h) * (format == .film135 ? 0.20 : 0.08))] {
            let units = floor(size.height / (h + 2 * endPerUnit))
            for candidate in [units - 1, units, units + 1] where candidate >= 1 {
                let height = candidate * h, width = candidate * w
                let scale = FilmStripLayout.pixelsPerMillimeter(CGSize(width: width, height: height), format: format)
                let physical = sidePerUnit == mm
                let side = ceil(physical ? scale : min(width, height) * 0.025)
                let end = ceil(physical ? scale * FilmStripLayout.edgeMillimeters(for: format)
                               : min(width, height) * (format == .film135 ? 0.20 : 0.08))
                if width + 2 * side == size.width, height + 2 * end == size.height {
                    return CGRect(x: side, y: end, width: width, height: height)
                }
            }
        }
        return nil
    }

    public static func apply(to source: CIImage, stock: String, number: Int = 1, format: FilmFormat = .film135) throws -> CIImage {
        let width = Int(source.extent.width.rounded()), height = Int(source.extent.height.rounded())
        guard width > 0, height > 0 else { throw CubeError.invalid("照片尺寸无效") }
        let gauge = min(width, height)
        let scale = FilmStripLayout.pixelsPerMillimeter(CGSize(width: width, height: height), format: format)
        let side = Int(ceil(scale))
        let end = Int(ceil(scale * FilmStripLayout.edgeMillimeters(for: format)))
        let fullW = width + side * 2, fullH = height + end * 2
        let key = "\(format.rawValue):\(width)x\(height):\(stock):\(number)" as NSString
        let background: CIImage
        if let stored = storage.images.object(forKey: key) { background = stored }
        else {
            guard let ctx = CGContext(data: nil, width: fullW, height: fullH, bitsPerComponent: 8, bytesPerRow: 0, space: ColorRenderer.sRGB, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CubeError.invalid("无法绘制片边") }
            ctx.setFillColor(CGColor(gray: 0.035, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: fullW, height: fullH))
            let w = CGFloat(gauge)
            if format == .film135 {
                for rect in FilmStripLayout.perforations(in: CGSize(width: fullW, height: fullH), pixelsPerMillimeter: scale) {
                        ctx.setFillColor(CGColor(red: 0.85, green: 0.86, blue: 0.83, alpha: 1))
                        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: w * 0.012, cornerHeight: w * 0.012, transform: nil)); ctx.fillPath()
                        ctx.setStrokeColor(CGColor(gray: 0.14, alpha: 1)); ctx.setLineWidth(max(0.5, w * 0.0008))
                        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: w * 0.012, cornerHeight: w * 0.012, transform: nil)); ctx.strokePath()
                }
            }
            let names = ["Portra 400": "KODAK PORTRA 400", "Pro 400H": "FUJI PRO 400H", "Gold 200": "KODAK GOLD 200", "Ektar 100": "KODAK EKTAR 100", "C200": "FUJI C200", "Vision3 500T": "KODAK 5219 500T"]
            let label = names[stock] ?? String(stock.uppercased().prefix(40))
            let font = CTFontCreateWithName("Menlo-Bold" as CFString, scale * (format == .film135 ? 1.15 : 1.35), nil)
            let color = CGColor(red: 0.83, green: 0.59, blue: 0.22, alpha: 1)
            func text(_ value: String, x: CGFloat, y: CGFloat) {
                ctx.saveGState(); ctx.translateBy(x: x, y: y)
                let line = CTLineCreateWithAttributedString(NSAttributedString(string: value, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
                ctx.textPosition = .zero; CTLineDraw(line, ctx); ctx.restoreGState()
            }
            let frame = String(format: "%02d", ((max(1, number) - 1) % 36) + 1)
            let baseline = scale * (format == .film135 ? 4.0 : 0.65)
            text(label, x: CGFloat(side) + scale, y: CGFloat(fullH) - baseline - scale)
            text("\(frame)  ▸  \(frame)A", x: CGFloat(fullW) - scale * 8, y: baseline)
            text(label, x: CGFloat(side) + scale, y: baseline)
            guard let image = ctx.makeImage() else { throw CubeError.invalid("片边生成失败") }
            background = CIImage(cgImage: image)
            storage.images.setObject(background, forKey: key)
        }
        let placed = source.transformed(by: CGAffineTransform(translationX: CGFloat(side) - source.extent.minX, y: CGFloat(end) - source.extent.minY))
        return placed.composited(over: background).cropped(to: background.extent)
    }
}

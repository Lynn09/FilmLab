// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum FilmStripLayout {
    public struct Strip: Sendable {
        public let format: FilmFormat
        public let indices: [Int]
    }

    public struct Geometry: Sendable {
        public let aperture: CGSize
        public let height: CGFloat
        public var cellWidth: CGFloat { aperture.width + 8 }
    }

    static func pixelsPerMillimeter(_ aperture: CGSize, format: FilmFormat) -> CGFloat {
        min(aperture.width, aperture.height) / (format == .film135 ? 24 : format == .sixFourFive ? 42 : 56)
    }

    static func edgeMillimeters(for format: FilmFormat) -> CGFloat {
        format == .film135 ? (35 - 24) / 2 : (61.5 - 56) / 2
    }

    public static func perforations(in size: CGSize, pixelsPerMillimeter scale: CGFloat) -> [CGRect] {
        guard scale > 0 else { return [] }
        let pitch = 4.75 * scale, width = 2.79 * scale, height = 1.98 * scale
        let edge = 1.65 * scale
        return stride(from: (pitch - width) / 2, through: size.width - width, by: pitch).flatMap { x in
            [CGRect(x: x, y: edge, width: width, height: height),
             CGRect(x: x, y: size.height - edge - height, width: width, height: height)]
        }
    }

    /// Input indices retain capture order; a format never wraps into gallery columns.
    public static func strips(for formats: [FilmFormat]) -> [Strip] {
        FilmFormat.allCases.compactMap { format in
            let indices = formats.indices.filter { formats[$0] == format }
            return indices.isEmpty ? nil : Strip(format: format, indices: indices)
        }
    }

    /// A common millimetre scale gives all 120 strips the same physical width.
    public static func geometry(for format: FilmFormat, framing: FilmFraming = .landscape) -> Geometry {
        let landscape: Geometry = switch format {
        case .film135: Geometry(aperture: CGSize(width: 144, height: 96), height: 140)
        case .sixFourFive: Geometry(aperture: CGSize(width: 224, height: 168), height: 244)
        case .sixSix: Geometry(aperture: CGSize(width: 224, height: 224), height: 244)
        case .sixSeven: Geometry(aperture: CGSize(width: 224.0 * 7 / 6, height: 224), height: 244)
        }
        let aperture = framing == .portrait
            ? CGSize(width: landscape.aperture.height, height: landscape.aperture.width) : landscape.aperture
        return Geometry(aperture: aperture, height: aperture.height + 8 * edgeMillimeters(for: format))
    }

    /// The saved JPEG is untouched; only its light-table thumbnail omits baked rebate.
    public static func aperture(in size: CGSize, format: FilmFormat, framing: FilmFraming = .landscape) -> CGRect {
        guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return .zero }
        let ratio = format.ratio(for: framing)
        let gaugeFactor = min(1, ratio.width / ratio.height)
        let mm: CGFloat = format == .film135 ? 24 : format == .sixFourFive ? 42 : 56
        let physical = (side: 1 / mm, end: edgeMillimeters(for: format) / mm)
        let legacy: (side: CGFloat, end: CGFloat) = (0.025, format == .film135 ? 0.20 : 0.08)
        let actual = size.width / size.height
        func error(_ candidate: (side: CGFloat, end: CGFloat)) -> CGFloat {
            abs(actual - (ratio.width / ratio.height + 2 * candidate.side * gaugeFactor) / (1 + 2 * candidate.end * gaugeFactor))
        }
        let (sideFactor, endFactor) = error(physical) <= error(legacy) ? physical : legacy
        let height = size.height / (1 + 2 * endFactor * gaugeFactor)
        let gauge = height * gaugeFactor
        let end = gauge * endFactor
        let side = gauge * sideFactor
        return CGRect(x: side, y: end, width: max(0, size.width - 2 * side), height: height)
    }
}

// SPDX-License-Identifier: GPL-3.0-only
import CoreImage

public enum FilmFraming: String, Codable, Sendable {
    case landscape, portrait
}

public enum FilmFormat: String, CaseIterable, Codable, Sendable {
    case film135, sixFourFive, sixSix, sixSeven

    var ratio: (width: CGFloat, height: CGFloat) {
        switch self {
        case .film135: (3, 2)
        case .sixFourFive: (4, 3)
        case .sixSix: (1, 1)
        case .sixSeven: (7, 6)
        }
    }

    func ratio(for framing: FilmFraming) -> (width: CGFloat, height: CGFloat) {
        framing == .portrait ? (ratio.height, ratio.width) : ratio
    }

    public var label: String { label(for: .landscape) }

    public func label(for framing: FilmFraming) -> String {
        let stockFormat: String
        switch self {
        case .film135: stockFormat = "135"
        case .sixFourFive: stockFormat = "120 · 645"
        case .sixSix: stockFormat = "120 · 6×6"
        case .sixSeven: stockFormat = "120 · 6×7"
        }
        let (width, height) = ratio(for: framing)
        return "\(stockFormat) · \(Int(width)):\(Int(height))"
    }
}

public enum FilmGate {
    /// Centered integer-pixel aperture at the selected aspect ratio and capture zoom.
    public static func crop(_ image: CIImage, format: FilmFormat = .film135, zoom: Double = 1,
                            framing: FilmFraming = .landscape) throws -> CIImage {
        let extent = image.extent
        let (widthUnits, heightUnits) = format.ratio(for: framing)
        let left = ceil(extent.minX), bottom = ceil(extent.minY)
        let availableWidth = floor(extent.maxX) - left
        let availableHeight = floor(extent.maxY) - bottom
        guard zoom.isFinite, zoom >= 1 else { throw CubeError.invalid("无效变焦倍率") }
        let units = floor(min(availableWidth / widthUnits, availableHeight / heightUnits) / zoom)
        guard units.isFinite, units >= 1 else { throw CubeError.invalid("照片尺寸不足以裁切为所选画幅") }
        let width = units * widthUnits, height = units * heightUnits
        return image.cropped(to: CGRect(x: left + floor((availableWidth - width) / 2),
                                        y: bottom + floor((availableHeight - height) / 2),
                                        width: width, height: height))
    }
}

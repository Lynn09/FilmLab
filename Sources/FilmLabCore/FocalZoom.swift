// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum FocalZoom {
    public static let presets = [28, 35, 50, 85]
    public static let range = 1.0...4.0

    public static func clamp(_ factor: Double) -> Double {
        guard factor.isFinite else { return range.lowerBound }
        return min(range.upperBound, max(range.lowerBound, factor))
    }

    public static func factor(for millimeters: Int, base: Double) -> Double? {
        guard base.isFinite, base > 0 else { return nil }
        let factor = Double(millimeters) / base
        return range.contains(factor) ? factor : nil
    }

    public static func estimatedBase(horizontalFieldOfView degrees: Double) -> Double? {
        guard degrees.isFinite, degrees > 0, degrees < 180 else { return nil }
        return 18 / tan(degrees * .pi / 360)
    }
}

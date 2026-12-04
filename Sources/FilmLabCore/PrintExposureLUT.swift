// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public enum PrintExposureLUT {
    /// Continuous approximation between neighboring physically baked half-stop LUTs.
    public static func resolve(ev: Double, load: (Double) throws -> CubeLUT) throws -> CubeLUT {
        guard ev.isFinite, (-1...1).contains(ev) else { throw CubeError.invalid("印相曝光超出范围") }
        let lower = floor(ev * 2) / 2
        let fraction = Float((ev - lower) * 2)
        let a = try load(lower)
        guard fraction > 0 else { return a }
        let b = try load(lower + 0.5)
        guard a.dimension == b.dimension, a.rgba.count == b.rgba.count else {
            throw CubeError.invalid("印相 LUT 尺寸不一致")
        }
        var result = Data(count: a.rgba.count)
        result.withUnsafeMutableBytes { output in
            a.rgba.withUnsafeBytes { left in
                b.rgba.withUnsafeBytes { right in
                    let dst = output.bindMemory(to: Float.self)
                    let lhs = left.bindMemory(to: Float.self), rhs = right.bindMemory(to: Float.self)
                    for index in dst.indices { dst[index] = lhs[index] + (rhs[index] - lhs[index]) * fraction }
                }
            }
        }
        return CubeLUT(dimension: a.dimension, rgba: result)
    }
}

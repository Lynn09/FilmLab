// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct CubeLUT: Sendable {
    public let dimension: Int
    public let rgba: Data

    init(dimension: Int, rgba: Data) { self.dimension = dimension; self.rgba = rgba }

    public init(text: String) throws {
        guard text.utf8.count < 12_000_000 else { throw CubeError.invalid("LUT 文件过大") }
        var size: Int?
        var values: [Float] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.components(separatedBy: "#")[0].trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let parts = line.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if parts[0] == "TITLE" { continue }
            if parts[0] == "LUT_3D_SIZE" {
                guard size == nil, parts.count == 2, let n = Int(parts[1]), (2...65).contains(n) else { throw CubeError.invalid("仅支持 2–65 阶 3D LUT") }
                size = n
                continue
            }
            if parts[0] == "DOMAIN_MIN" || parts[0] == "DOMAIN_MAX" {
                let expected: Float = parts[0] == "DOMAIN_MIN" ? 0 : 1
                guard parts.count == 4, parts.dropFirst().allSatisfy({ Float($0) == expected }) else { throw CubeError.invalid("仅支持 0–1 输入域") }
                continue
            }
            guard let n = size, parts.count == 3, values.count < n*n*n*4 else { throw CubeError.invalid("LUT 格式或数据长度无效") }
            let rgb = parts.compactMap(Float.init)
            guard rgb.count == 3, rgb.allSatisfy({ $0.isFinite }) else { throw CubeError.invalid("LUT 包含无效颜色") }
            values.append(contentsOf: rgb)
            values.append(1)
        }
        guard let n = size, values.count == n*n*n*4 else { throw CubeError.invalid("LUT 数据不完整") }
        dimension = n
        rgba = values.withUnsafeBytes { Data($0) }
    }
}
public enum CubeError: LocalizedError {
    case invalid(String)
    public var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}

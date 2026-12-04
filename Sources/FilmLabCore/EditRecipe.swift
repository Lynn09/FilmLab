// SPDX-License-Identifier: GPL-3.0-only
import Foundation

public struct EditRecipe: Codable, Equatable, Sendable {
    public let sourceURL: URL
    public var schemaVersion = 1
    public var exposureEV = 0.0
    public var filmProfile = "kodak_portra_400"
    public var printProfile = "kodak_portra_endura"
    public var grainSeed: UInt64 = 0

    public init(sourceURL: URL) { self.sourceURL = sourceURL }
    public func validate() throws {
        guard schemaVersion == 1 else { throw RecipeError.unsupportedVersion(schemaVersion) }
        guard exposureEV.isFinite else { throw RecipeError.nonFiniteExposure }
    }

    private enum CodingKeys: String, CodingKey {
        case sourceURL, schemaVersion, exposureEV, filmProfile, printProfile, grainSeed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sourceURL = try container.decode(URL.self, forKey: .sourceURL)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        exposureEV = try container.decode(Double.self, forKey: .exposureEV)
        filmProfile = try container.decode(String.self, forKey: .filmProfile)
        printProfile = try container.decode(String.self, forKey: .printProfile)
        grainSeed = try container.decode(UInt64.self, forKey: .grainSeed)
        try validate()
    }
}

public enum RecipeError: Error, Equatable {
    case unsupportedVersion(Int)
    case nonFiniteExposure
}

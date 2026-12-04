import Foundation
import XCTest
@testable import FilmLabCore

final class EditRecipeTests: XCTestCase {
    func testSavedEditsRetainOriginalReferenceAndParameters() throws {
        let original = URL(fileURLWithPath: "/photos/original.dng")
        var recipe = EditRecipe(sourceURL: original)
        recipe.exposureEV = 1.25
        recipe.filmProfile = "kodak_portra_400"
        recipe.printProfile = "kodak_portra_endura"
        recipe.grainSeed = 42
        let restored = try JSONDecoder().decode(EditRecipe.self, from: JSONEncoder().encode(recipe))
        XCTAssertEqual(restored, recipe)
        XCTAssertEqual(restored.sourceURL, original)
    }

    func testInvalidExposureCannotEnterRenderPipeline() {
        var recipe = EditRecipe(sourceURL: URL(fileURLWithPath: "/photos/original.dng"))
        for invalid in [Double.nan, .infinity, -.infinity] {
            recipe.exposureEV = invalid
            XCTAssertThrowsError(try recipe.validate())
        }
    }

    func testFutureRecipeVersionIsRejectedRatherThanMisinterpreted() throws {
        let recipe = EditRecipe(sourceURL: URL(fileURLWithPath: "/photos/original.dng"))
        let data = try JSONEncoder().encode(recipe)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["schemaVersion"] = 999
        let future = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try JSONDecoder().decode(EditRecipe.self, from: future))
    }
}

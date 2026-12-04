import XCTest
@testable import FilmLabCore
final class PrintExposureTests: XCTestCase {
    private func cube(_ value: Float) throws -> CubeLUT {
        try CubeLUT(text: "LUT_3D_SIZE 2\n" + Array(repeating: "\(value) \(value) \(value)", count: 8).joined(separator: "\n"))
    }
    func testIntermediateExposureInterpolatesAdjacentPhysicalStops() throws {
        var stops: [Double] = []
        let lut = try PrintExposureLUT.resolve(ev: 0.25) { stop in
            stops.append(stop)
            return try cube(Float(stop + 1) / 2)
        }
        XCTAssertEqual(stops, [0, 0.5])
        let values = lut.rgba.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        XCTAssertEqual(values[0], 0.625, accuracy: 0.00001)
        XCTAssertEqual(values[3], 1)
    }
    func testExactStopsLoadOnlyTheirOriginalLUT() throws {
        for stop in [-1.0, -0.5, 0, 0.5, 1] {
            var loads: [Double] = []
            _ = try PrintExposureLUT.resolve(ev: stop) { ev in loads.append(ev); return try cube(0.5) }
            XCTAssertEqual(loads, [stop])
        }
    }
    func testRejectsInvalidExposure() {
        for ev in [Double.nan, .infinity, -1.01, 1.01] {
            XCTAssertThrowsError(try PrintExposureLUT.resolve(ev: ev) { _ in try cube(0) })
        }
    }
}

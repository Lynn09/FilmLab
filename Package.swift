// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FilmLab",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FilmLabCore", targets: ["FilmLabCore"])],
    targets: [
        .target(name: "FilmLabCore"),
        .testTarget(name: "FilmLabCoreTests", dependencies: ["FilmLabCore"])
    ]
)

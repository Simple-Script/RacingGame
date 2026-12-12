// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "RacingGame",
    products: [
        .executable(name: "RacingGame", targets: ["RacingApp"]),
        .executable(name: "RacingSim", targets: ["RacingSim"]),
        .library(name: "RacingCore", targets: ["RacingCore"]),
    ],
    targets: [
        .target(name: "RacingCore", path: "Sources/RacingCore"),
        .target(name: "RacingRender", dependencies: ["RacingCore"], path: "Sources/RacingRender"),
        .executableTarget(name: "RacingApp", dependencies: ["RacingCore", "RacingRender"], path: "Sources/RacingApp"),
        .executableTarget(name: "RacingSim", dependencies: ["RacingCore", "RacingRender"], path: "Sources/RacingSim"),
    ]
)

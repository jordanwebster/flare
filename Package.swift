// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Flare",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "FlareCore", targets: ["FlareCore"]),
        .executable(name: "Flare", targets: ["Flare"])
    ],
    targets: [
        .target(
            name: "FlareCore",
            path: "Sources/FlareCore"
        ),
        .executableTarget(
            name: "Flare",
            dependencies: ["FlareCore"],
            path: "Sources/Flare"
        ),
        .testTarget(
            name: "FlareCoreTests",
            dependencies: ["FlareCore"],
            path: "Tests/FlareCoreTests"
        )
    ]
)

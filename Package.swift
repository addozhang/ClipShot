// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "ClipShot",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ClipShotCore", targets: ["ClipShotCore"]),
        .executable(name: "ClipShot", targets: ["ClipShot"])
    ],
    targets: [
        .target(
            name: "ClipShotCore",
            path: "Sources/ClipShotCore"
        ),
        .executableTarget(
            name: "ClipShot",
            dependencies: ["ClipShotCore"],
            path: "Sources/ClipShot"
        ),
        .testTarget(
            name: "ClipShotCoreTests",
            dependencies: ["ClipShotCore"],
            path: "Tests/ClipShotCoreTests"
        )
    ]
)

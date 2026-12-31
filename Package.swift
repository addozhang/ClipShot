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
    dependencies: [
        // Patch-level updates only: build-app.sh signs Sparkle's nested XPC services by hand.
        .package(url: "https://github.com/sparkle-project/Sparkle", .upToNextMinor(from: "2.10.1"))
    ],
    targets: [
        .target(
            name: "ClipShotCore",
            path: "Sources/ClipShotCore"
        ),
        .executableTarget(
            name: "ClipShot",
            dependencies: [
                "ClipShotCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/ClipShot",
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "ClipShotCoreTests",
            dependencies: ["ClipShotCore"],
            path: "Tests/ClipShotCoreTests"
        )
    ]
)

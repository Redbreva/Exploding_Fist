// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ExplodingFist",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "ExplodingFistCore", targets: ["ExplodingFistCore"]),
        .executable(name: "ExplodingFistApp", targets: ["ExplodingFistApp"])
    ],
    targets: [
        .target(
            name: "ExplodingFistCore",
            path: "Sources/ExplodingFistCore"
        ),
        .executableTarget(
            name: "ExplodingFistApp",
            dependencies: ["ExplodingFistCore"],
            path: "Sources/ExplodingFistApp",
            resources: [
                .copy("Resources/HiRes")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "ExplodingFistCoreTests",
            dependencies: ["ExplodingFistCore"],
            path: "Tests/ExplodingFistCoreTests"
        )
    ]
)

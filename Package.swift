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
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.1.1"),
    ],
    targets: [
        .target(
            name: "ExplodingFistCore",
            path: "Sources/ExplodingFistCore"
        ),
        .executableTarget(
            name: "ExplodingFistApp",
            dependencies: [
                "ExplodingFistCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCIconMask", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit"),
            ],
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

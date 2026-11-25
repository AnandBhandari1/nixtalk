// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "NixTalk",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.4")
    ],
    targets: [
        .binaryTarget(name: "llama", path: "vendor/llama.xcframework"),
        .executableTarget(
            name: "NixTalk",
            dependencies: [
                .product(name: "FluidAudio", package: "FluidAudio"),
                "llama"
            ],
            path: "Sources/NixTalk"
        )
    ]
)

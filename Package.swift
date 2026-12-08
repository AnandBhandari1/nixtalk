// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NixTalk",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.4")
    ],
    targets: [
        .executableTarget(
            name: "NixTalk",
            dependencies: [.product(name: "FluidAudio", package: "FluidAudio")],
            path: "Sources/NixTalk"
        ),
        .testTarget(
            name: "NixTalkTests",
            dependencies: ["NixTalk"],
            path: "Tests/NixTalkTests"
        )
    ]
)

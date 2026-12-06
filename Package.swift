// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NixTalk",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "NixTalk",
            path: "Sources/NixTalk"
        ),
        .testTarget(
            name: "NixTalkTests",
            dependencies: ["NixTalk"],
            path: "Tests/NixTalkTests"
        )
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacTool",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MacTool"),
        .testTarget(name: "MacToolTests", dependencies: ["MacTool"]),
    ],
    swiftLanguageModes: [.v5]
)

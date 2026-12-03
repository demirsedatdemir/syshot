// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "syshot",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "syshot", path: "Sources/syshot")
    ]
)

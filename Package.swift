// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "SnowDesk",
    platforms: [.macOS(.v12)],
    targets: [
        .executableTarget(name: "SnowDesk", path: "Sources/SnowDesk")
    ]
)

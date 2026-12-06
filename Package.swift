// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "NeetHubCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "NeetHubCore", path: "Core"),
        .testTarget(name: "NeetHubTests", dependencies: ["NeetHubCore"], path: "Tests")
    ]
)

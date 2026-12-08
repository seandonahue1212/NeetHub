// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "LeetBoardCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "LeetBoardCore", path: "Core"),
        .testTarget(name: "LeetBoardTests", dependencies: ["LeetBoardCore"], path: "Tests")
    ]
)

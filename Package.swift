// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "SolveGridCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "SolveGridCore", path: "Core"),
        .testTarget(name: "SolveGridTests", dependencies: ["SolveGridCore"], path: "Tests")
    ]
)

// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Pithead",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PitheadCore"),
        .executableTarget(name: "Pithead", dependencies: ["PitheadCore"]),
        .testTarget(name: "PitheadCoreTests", dependencies: ["PitheadCore"]),
    ],
    swiftLanguageModes: [.v5]
)

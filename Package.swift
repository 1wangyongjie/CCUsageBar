// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CCUsageBar",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "CCUsageCore"),
        .executableTarget(name: "CCUsageBar", dependencies: ["CCUsageCore"]),
        .testTarget(name: "CCUsageCoreTests", dependencies: ["CCUsageCore"]),
    ]
)

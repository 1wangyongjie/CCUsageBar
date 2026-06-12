// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "CCUsageBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CCUsageCore"),
        .executableTarget(name: "CCUsageBar", dependencies: ["CCUsageCore"]),
        // 测试用可执行 target（本机仅有 Command Line Tools，无 XCTest）。
        // 用 `swift run CCUsageTests` 运行；零依赖自写断言 harness。
        .executableTarget(name: "CCUsageTests", dependencies: ["CCUsageCore"]),
    ]
)

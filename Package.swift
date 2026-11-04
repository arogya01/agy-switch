// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AGYSwitch",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "AGYSwitch",
            path: "Sources/AGYSwitch"
        ),
        .testTarget(
            name: "AGYSwitchTests",
            dependencies: ["AGYSwitch"],
            path: "Tests/AGYSwitchTests"
        ),
    ]
)

// swift-tools-version: 6.2
// Spike: native Demucs separation for practicekit. Not shipped.

import PackageDescription

let package = Package(
    name: "SeparationCompare",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/arraypress/swift-vocal-isolation.git", exact: "1.3.1")
    ],
    targets: [
        .executableTarget(
            name: "SeparationCompare",
            dependencies: [.product(name: "VocalIsolation", package: "swift-vocal-isolation")]
        )
    ]
)

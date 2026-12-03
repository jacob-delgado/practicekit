// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "PracticeKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Audio", targets: ["Audio"]),
        .library(name: "Library", targets: ["Library"]),
        .library(name: "Analysis", targets: ["Analysis"]),
    ],
    targets: [
        .target(name: "Audio"),
        .target(name: "Library", dependencies: ["Audio"]),
        .testTarget(name: "LibraryTests", dependencies: ["Library", "Audio"]),
        .target(name: "Analysis", dependencies: ["Audio"]),
        .testTarget(name: "AnalysisTests", dependencies: ["Analysis", "Audio"]),
    ],
    swiftLanguageModes: [.v6]
)

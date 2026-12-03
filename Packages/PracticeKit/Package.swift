// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "PracticeKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Library", targets: ["Library"]),
        .library(name: "Analysis", targets: ["Analysis"]),
    ],
    targets: [
        .target(name: "Library"),
        .testTarget(name: "LibraryTests", dependencies: ["Library"]),
        .target(name: "Analysis", dependencies: ["Library"]),
        .testTarget(name: "AnalysisTests", dependencies: ["Analysis", "Library"]),
    ],
    swiftLanguageModes: [.v6]
)

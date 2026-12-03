// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "PracticeKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Audio", targets: ["Audio"]),
        .library(name: "Library", targets: ["Library"]),
        .library(name: "Analysis", targets: ["Analysis"]),
        .library(name: "Stretch", targets: ["Stretch"]),
        .library(name: "AudioEngine", targets: ["AudioEngine"]),
        .library(name: "Separation", targets: ["Separation"]),
        .library(name: "Pipeline", targets: ["Pipeline"]),
        .library(name: "Journal", targets: ["Journal"]),
        .library(name: "Navigation", targets: ["Navigation"]),
        .library(name: "Practice", targets: ["Practice"]),
        .library(name: "Metronome", targets: ["Metronome"]),
        .library(name: "Tuner", targets: ["Tuner"]),
        .library(name: "Theory", targets: ["Theory"]),
        .library(name: "Backup", targets: ["Backup"]),
        .library(name: "Controllers", targets: ["Controllers"]),
        .library(name: "Reports", targets: ["Reports"]),
        .library(name: "Updates", targets: ["Updates"]),
    ],
    dependencies: [
        // Demucs on Core AI (MIT). Exact pin; approved 2026-12-02 (see NOTICE).
        .package(url: "https://github.com/arraypress/swift-vocal-isolation.git", exact: "1.3.1"),
        // In-app updates (MIT): a binary framework whose checksum SwiftPM
        // verifies. Exact pin; approved 2026-12-03 (see NOTICE).
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "Audio"),
        .testTarget(name: "AudioTests", dependencies: ["Audio"]),
        .target(name: "Library", dependencies: ["Audio", "Theory"]),
        .testTarget(name: "LibraryTests", dependencies: ["Library", "Audio", "Theory"]),
        .target(name: "Analysis", dependencies: ["Audio"]),
        .testTarget(name: "AnalysisTests", dependencies: ["Analysis", "Audio"]),
        // Signalsmith Stretch (MIT, vendored in ThirdParty/) behind a C interface.
        .target(
            name: "CSignalsmith",
            cxxSettings: [
                .headerSearchPath("../../ThirdParty/signalsmith-stretch/include"),
                .headerSearchPath("../../ThirdParty/signalsmith-linear/include"),
                .define("SIGNALSMITH_USE_ACCELERATE"),
                // Spectral processing is ~10x slower unoptimized; the player needs
                // real time even in Debug builds.
                .unsafeFlags(["-O3"]),
            ],
            linkerSettings: [.linkedFramework("Accelerate")]
        ),
        .target(name: "Stretch", dependencies: ["Audio", "CSignalsmith"]),
        .testTarget(name: "StretchTests", dependencies: ["Stretch", "Audio"]),
        .target(name: "AudioEngine", dependencies: ["Audio", "Library", "Stretch", "Metronome"]),
        .testTarget(
            name: "AudioEngineTests",
            dependencies: ["AudioEngine", "Audio", "Library", "Metronome"]),
        .target(
            name: "Separation",
            dependencies: [
                "Audio", "Library",
                .product(name: "VocalIsolation", package: "swift-vocal-isolation"),
            ]),
        .testTarget(name: "SeparationTests", dependencies: ["Separation", "Audio", "Library"]),
        .target(
            name: "Pipeline",
            dependencies: ["Audio", "Library", "Analysis", "Separation", "Stretch"]),
        .testTarget(name: "PipelineTests", dependencies: ["Pipeline", "Audio", "Library"]),
        .target(name: "Journal"),
        .testTarget(name: "JournalTests", dependencies: ["Journal"]),
        .target(name: "Navigation"),
        .testTarget(name: "NavigationTests", dependencies: ["Navigation"]),
        .target(name: "Practice", dependencies: ["Theory"]),
        .testTarget(name: "PracticeTests", dependencies: ["Practice", "Theory"]),
        .target(name: "Metronome"),
        .testTarget(name: "MetronomeTests", dependencies: ["Metronome"]),
        .target(name: "Tuner"),
        .testTarget(name: "TunerTests", dependencies: ["Tuner"]),
        .target(name: "Theory"),
        .testTarget(name: "TheoryTests", dependencies: ["Theory"]),
        .target(name: "Backup", dependencies: ["Library", "Journal"]),
        .testTarget(name: "BackupTests", dependencies: ["Backup", "Library", "Journal"]),
        .target(name: "Controllers"),
        .testTarget(name: "ControllersTests", dependencies: ["Controllers"]),
        .target(name: "Reports", dependencies: ["Journal"]),
        .testTarget(name: "ReportsTests", dependencies: ["Reports", "Journal"]),
        .target(name: "Updates", dependencies: [.product(name: "Sparkle", package: "Sparkle")]),
        .testTarget(name: "UpdatesTests", dependencies: ["Updates"]),
    ],
    swiftLanguageModes: [.v6],
    cxxLanguageStandard: .cxx17
)

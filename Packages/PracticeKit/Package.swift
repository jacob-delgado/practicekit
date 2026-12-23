// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "PracticeKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Audio", targets: ["Audio"]),
        .library(name: "PracticeVocabulary", targets: ["PracticeVocabulary"]),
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
        .library(name: "Quiz", targets: ["Quiz"]),
        .library(name: "Tabs", targets: ["Tabs"]),
        .library(name: "Controllers", targets: ["Controllers"]),
        .library(name: "Reports", targets: ["Reports"]),
        .library(name: "SongTempo", targets: ["SongTempo"]),
        .library(name: "Coaching", targets: ["Coaching"]),
        .library(name: "Updates", targets: ["Updates"]),
        // LAME (LGPL) as its own dynamic library, embedded in the app and
        // loaded at run time, so it stays a separate, replaceable library.
        .library(name: "LAME", type: .dynamic, targets: ["CLAME"]),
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
        // What the journal stores, in words every module shares: only the
        // music's own values, so the journal can name it without Practice
        // or Library.
        .target(name: "PracticeVocabulary", dependencies: ["Theory"]),
        .testTarget(
            name: "PracticeVocabularyTests", dependencies: ["PracticeVocabulary", "Theory"]),
        .target(name: "Library", dependencies: ["Audio", "PracticeVocabulary", "Theory"]),
        .testTarget(
            name: "LibraryTests",
            dependencies: ["Library", "Audio", "PracticeVocabulary", "Theory"]),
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
        .target(
            name: "AudioEngine",
            dependencies: [
                "Audio", "Library", "PracticeVocabulary", "Stretch", "Metronome", "Theory", "Tuner",
            ]),
        .testTarget(
            name: "AudioEngineTests",
            dependencies: [
                "AudioEngine", "Audio", "Library", "Metronome", "PracticeVocabulary", "Theory",
                "Tuner",
            ]),
        .target(
            name: "Separation",
            dependencies: [
                "Audio", "Library", "PracticeVocabulary",
                .product(name: "VocalIsolation", package: "swift-vocal-isolation"),
            ]),
        .testTarget(
            name: "SeparationTests",
            dependencies: ["Separation", "Audio", "Library", "PracticeVocabulary"]),
        .target(
            name: "Pipeline",
            dependencies: [
                "Audio", "Library", "Analysis", "PracticeVocabulary", "Separation", "Stretch",
            ]),
        // The tests link LAME's code, so MP3Encoder finds it as it finds the
        // app's embedded libLAME.
        .testTarget(
            name: "PipelineTests",
            dependencies: [
                "Pipeline", "Audio", "Library", "PracticeVocabulary", "Separation", "CLAME",
            ]),
        .target(name: "Journal", dependencies: ["PracticeVocabulary", "Theory"]),
        // Quiz only as the oracle a quiz day's kept standings must equal
        // (QuizRating), which Journal itself can't import.
        .testTarget(
            name: "JournalTests",
            dependencies: ["Journal", "PracticeVocabulary", "Quiz", "Theory"],
            // `just journal-shape` writes the listing and the record of
            // versions the shape test reads.
            exclude: ["Shape/journal.shape.txt", "Shape/journal.versions.txt"]),
        // `just journal-timings` alone runs it, in a release build: each
        // screen's journal reads timed on a seeded decade.
        .testTarget(
            name: "JournalTimingsTests",
            dependencies: [
                "Coaching", "Journal", "Practice", "PracticeVocabulary", "Quiz", "Reports",
            ]),
        .target(name: "Navigation"),
        .testTarget(name: "NavigationTests", dependencies: ["Navigation"]),
        .target(name: "Practice", dependencies: ["PracticeVocabulary", "Theory"]),
        .testTarget(
            name: "PracticeTests", dependencies: ["Practice", "PracticeVocabulary", "Theory"]),
        .target(name: "Metronome"),
        .testTarget(name: "MetronomeTests", dependencies: ["Metronome"]),
        .target(name: "Tuner", dependencies: ["Theory"]),
        .testTarget(name: "TunerTests", dependencies: ["Tuner", "Theory"]),
        .target(name: "Theory"),
        .testTarget(name: "TheoryTests", dependencies: ["Theory"]),
        .target(name: "Quiz", dependencies: ["Practice", "PracticeVocabulary", "Theory"]),
        .testTarget(name: "QuizTests", dependencies: ["Quiz", "PracticeVocabulary", "Theory"]),
        .target(name: "Tabs", dependencies: ["Library", "PracticeVocabulary", "Theory"]),
        .testTarget(
            name: "TabsTests", dependencies: ["Tabs", "Library", "PracticeVocabulary", "Theory"]),
        .target(name: "Controllers"),
        .testTarget(name: "ControllersTests", dependencies: ["Controllers"]),
        .target(
            name: "Reports", dependencies: ["Journal", "Practice", "PracticeVocabulary", "Theory"]),
        .testTarget(name: "ReportsTests", dependencies: ["Reports", "Journal"]),
        .target(name: "Coaching", dependencies: ["Journal", "Practice", "Theory"]),
        .testTarget(
            name: "CoachingTests", dependencies: ["Coaching", "Journal", "Practice", "Theory"]),
        .target(
            name: "SongTempo",
            dependencies: ["Library", "Journal", "Practice", "PracticeVocabulary"]),
        .testTarget(
            name: "SongTempoTests",
            dependencies: ["SongTempo", "Library", "Journal", "Practice", "PracticeVocabulary"]),
        .target(name: "Updates", dependencies: [.product(name: "Sparkle", package: "Sparkle")]),
        // LAME 3.100's encoder, verbatim (ThirdParty/README.md); its
        // configuration is Config/lame/config.h. Nothing links it: the
        // LAME product above is loaded at run time by Pipeline's MP3Encoder.
        .target(
            name: "CLAME",
            path: "ThirdParty/lame",
            // The SSE quantizer is x86 only; its header is still included.
            exclude: [
                "COPYING", "LICENSE", "README", "libmp3lame/vector/xmm_quantize_sub.c",
                "libmp3lame/vector/Makefile.am", "libmp3lame/vector/Makefile.in",
                "libmp3lame/vector/lame_intrin.h",
            ],
            sources: ["libmp3lame"],
            publicHeadersPath: "include",
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("../../Config/lame"),
                .headerSearchPath("libmp3lame"),
                // Not our code, so not in coverage; instrumenting it also
                // left the library unlinkable without the profiling runtime.
                .unsafeFlags(["-fno-profile-instr-generate", "-fno-coverage-mapping"]),
            ]),
        .testTarget(name: "UpdatesTests", dependencies: ["Updates"]),
    ],
    swiftLanguageModes: [.v6],
    cxxLanguageStandard: .cxx17
)

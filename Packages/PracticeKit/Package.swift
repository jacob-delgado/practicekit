// swift-tools-version: 6.2

import PackageDescription

// A module's CLAUDE.md, its rules for whoever changes it, is no source.
let guide = ["CLAUDE.md"]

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
        .library(name: "Acknowledgments", targets: ["Acknowledgments"]),
    ],
    dependencies: [
        // Demucs on Core AI (MIT). Exact pin; approved 2026-12-02 (see NOTICE).
        .package(url: "https://github.com/arraypress/swift-vocal-isolation.git", exact: "1.9.0"),
        // In-app updates (MIT): a binary framework whose checksum SwiftPM
        // verifies. Exact pin; approved 2026-12-03 (see NOTICE).
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
        // LAME (LGPL, vendored; see NOTICE) in a package of its own, so a
        // target here links its dynamic library and never takes in its code.
        .package(path: "../LAME"),
    ],
    targets: [
        .target(name: "Audio", exclude: guide),
        .testTarget(name: "AudioTests", dependencies: ["Audio"]),
        // What the journal stores, in words every module shares: only the
        // music's own values, so the journal can name it without Practice
        // or Library.
        .target(name: "PracticeVocabulary", dependencies: ["Theory"], exclude: guide),
        .testTarget(
            name: "PracticeVocabularyTests", dependencies: ["PracticeVocabulary", "Theory"]),
        .target(name: "Library", dependencies: ["Audio", "PracticeVocabulary", "Theory"]),
        .testTarget(
            name: "LibraryTests",
            dependencies: ["Library", "Audio", "PracticeVocabulary", "Theory", "TestPictures"]),
        // The pictures the library's and the pipeline's cover tests make:
        // one of a color, one hiding a secret beside its picture, and a
        // PNG made byte by byte.
        .target(name: "TestPictures", path: "Tests/TestPictures"),
        .target(name: "Analysis", dependencies: ["Audio"]),
        .testTarget(name: "AnalysisTests", dependencies: ["Analysis", "Audio"]),
        // Signalsmith Stretch (MIT, vendored in ThirdParty/) behind a C interface.
        .target(
            name: "CSignalsmith",
            cxxSettings: [
                // Its headers are read as a system library's: vendored as
                // released, never edited, so their warnings aren't this
                // project's to act on. The wrapper's own still show.
                .unsafeFlags(
                    ["signalsmith-stretch", "signalsmith-linear"].flatMap {
                        ["-isystem", "\(Context.packageDirectory)/ThirdParty/\($0)/include"]
                    }),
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
            ],
            exclude: guide),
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
        // MP3Encoder calls LAME through its C module, linking its library.
        .target(
            name: "Pipeline",
            dependencies: [
                "Audio", "Library", "Analysis", "PracticeVocabulary", "Separation", "Stretch",
                .product(name: "LAME", package: "LAME"),
            ],
            exclude: guide),
        // LAME too, to check that the encoder's LAME is a library of its own.
        .testTarget(
            name: "PipelineTests",
            dependencies: [
                "Pipeline", "Audio", "Library", "PracticeVocabulary", "Separation", "TestPictures",
                .product(name: "LAME", package: "LAME"),
            ]),
        .target(name: "Journal", dependencies: ["PracticeVocabulary", "Theory"], exclude: guide),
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
        .target(name: "Practice", dependencies: ["PracticeVocabulary", "Theory"], exclude: guide),
        .testTarget(
            name: "PracticeTests", dependencies: ["Practice", "PracticeVocabulary", "Theory"]),
        .target(name: "Metronome"),
        .testTarget(name: "MetronomeTests", dependencies: ["Metronome"]),
        .target(name: "Tuner", dependencies: ["Theory"]),
        .testTarget(name: "TunerTests", dependencies: ["Tuner", "Theory"]),
        .target(name: "Theory"),
        .testTarget(name: "TheoryTests", dependencies: ["Theory"]),
        .target(
            name: "Quiz", dependencies: ["Practice", "PracticeVocabulary", "Theory"], exclude: guide
        ),
        .testTarget(name: "QuizTests", dependencies: ["Quiz", "PracticeVocabulary", "Theory"]),
        .target(name: "Tabs", dependencies: ["Library", "PracticeVocabulary", "Theory"]),
        .testTarget(
            name: "TabsTests", dependencies: ["Tabs", "Library", "PracticeVocabulary", "Theory"]),
        .target(name: "Controllers", dependencies: ["PracticeVocabulary"]),
        .testTarget(name: "ControllersTests", dependencies: ["Controllers"]),
        .target(
            name: "Reports", dependencies: ["Journal", "Practice", "PracticeVocabulary", "Theory"],
            exclude: guide),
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
        .testTarget(name: "UpdatesTests", dependencies: ["Updates"]),
        .target(name: "Acknowledgments"),
        .testTarget(name: "AcknowledgmentsTests", dependencies: ["Acknowledgments"]),
    ],
    swiftLanguageModes: [.v6],
    cxxLanguageStandard: .cxx17
)

// On CI (CI=true, as GitHub Actions sets it) a warning in this package's
// code fails the build, as in the app's; here it stays a warning, so work
// in progress builds. It is set here, target by target, because the flag
// on xcodebuild's command line reaches the remote packages too, where it
// conflicts with the one that suppresses their warnings
// (.claude/rules/build-tooling.md, *Warnings*).
if Context.environment["CI"] == "true" {
    for target in package.targets {
        if target.name == "CSignalsmith" {
            target.cxxSettings = (target.cxxSettings ?? []) + [.treatAllWarnings(as: .error)]
        } else {
            target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error)]
        }
    }
}

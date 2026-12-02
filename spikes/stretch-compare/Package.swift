// swift-tools-version: 6.0
// Spike: compare time-stretch/pitch-shift engines for practicekit.
// Not shipped. rubberband links the Homebrew build here; the app would vendor it.

import PackageDescription

let package = Package(
    name: "StretchCompare",
    platforms: [.macOS(.v15)],
    targets: [
        .target(
            name: "CSignalsmith",
            cxxSettings: [
                .headerSearchPath("../../Vendor/signalsmith-stretch-1.4.0/include"),
                .headerSearchPath("../../Vendor/linear-0.6.4/include"),
                .define("SIGNALSMITH_USE_ACCELERATE"),
            ],
            linkerSettings: [.linkedFramework("Accelerate")]
        ),
        .systemLibrary(name: "CRubberBand", pkgConfig: "rubberband"),
        .executableTarget(
            name: "StretchCompare",
            dependencies: ["CSignalsmith", "CRubberBand"]
        ),
    ],
    cxxLanguageStandard: .cxx17
)

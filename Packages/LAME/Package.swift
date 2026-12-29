// swift-tools-version: 6.2

import PackageDescription

// Never instrumented for coverage. A Debug build of the app's scheme
// instruments every target, since the scheme's tests gather coverage, then
// links this C-only library without the profiling runtime:
// ___llvm_profile_runtime is undefined. Release builds turn coverage off
// (just build-release, and release.yml). SwiftPM refuses unsafeFlags only in
// a package required by version; LAME is a local package.
let withoutCoverage: CSetting = .unsafeFlags([
    "-fno-profile-instr-generate", "-fno-coverage-mapping",
])

// LAME's own sources build with their warnings unshown: they are LAME's
// as released and never edited here (CLAUDE.md), so no warning in them is
// this project's to act on. AccelerateFFT, PracticeKit's change, keeps
// its warnings.
let withoutWarnings: CSetting = .unsafeFlags(["-w"])

// LAME (LGPL) in a package of its own, so that it builds only as its own
// dynamic library: a target that depends on the LAME product links the
// library and calls LAME through its C module, and LAME's code never
// enters that target. A target depending on LAME's target in its own
// package would take LAME's code in instead. NOTICE says why this matters.
let package = Package(
    name: "LAME",
    platforms: [.macOS("27.0")],
    products: [
        // libLAME.dylib from SwiftPM; LAME.framework from Xcode, embedded in
        // the app's Frameworks, where it can be replaced.
        .library(name: "LAME", type: .dynamic, targets: ["CLAME"])
    ],
    targets: [
        // LAME 3.100's encoder, verbatim (ThirdParty/README.md), but for
        // fft.c, which AccelerateFFT replaces; its configuration is
        // Config/config.h.
        .target(
            name: "CLAME",
            dependencies: ["AccelerateFFT"],
            path: "ThirdParty/lame",
            // fft.c may fall under the GPL (NOTICE), and so may the SSE
            // quantizer, whose fht_SSE2 is fft.c's transform in SSE: it
            // stays out whatever the architectures. Its header is still
            // included.
            exclude: [
                "COPYING", "LICENSE", "README", "libmp3lame/fft.c",
                "libmp3lame/vector/xmm_quantize_sub.c", "libmp3lame/vector/Makefile.am",
                "libmp3lame/vector/Makefile.in", "libmp3lame/vector/lame_intrin.h",
            ],
            sources: ["libmp3lame"],
            publicHeadersPath: "include",
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("../../Config"),
                .headerSearchPath("libmp3lame"),
                withoutCoverage,
                withoutWarnings,
            ]),
        // PracticeKit's change to LAME (NOTICE): fft.h's functions on
        // Accelerate's vDSP, in place of fft.c's, built into LAME's library
        // with CLAME. It reads LAME's own headers and has none of its own,
        // but SwiftPM asks a C target for a public headers folder, include/
        // by default: empty but for git's placeholder, it keeps the sources
        // off the include path of the targets that depend on this one.
        .target(
            name: "AccelerateFFT",
            path: "AccelerateFFT",
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("../Config"),
                .headerSearchPath("../ThirdParty/lame/include"),
                .headerSearchPath("../ThirdParty/lame/libmp3lame"),
                withoutCoverage,
            ],
            linkerSettings: [.linkedFramework("Accelerate")]),
        // fft.c as LAME releases it, under other names, beside AccelerateFFT,
        // and the exact transform both compute, for the tests: a target only
        // they use, in no product.
        .target(
            name: "FFTComparison",
            dependencies: ["AccelerateFFT"],
            path: "Tests/FFTComparison",
            cSettings: [
                .define("HAVE_CONFIG_H"),
                .headerSearchPath("../../Config"),
                .headerSearchPath("../../ThirdParty/lame/include"),
                .headerSearchPath("../../ThirdParty/lame/libmp3lame"),
            ]),
        .testTarget(name: "AccelerateFFTTests", dependencies: ["FFTComparison"]),
    ]
)

// On CI (CI=true) a warning in this project's code here fails the build,
// as in PracticeKit's (its Package.swift says why it is set here). LAME's
// own sources show none (withoutWarnings).
if Context.environment["CI"] == "true" {
    for target in package.targets where target.name != "CLAME" {
        if target.name == "AccelerateFFT" || target.name == "FFTComparison" {
            target.cSettings = (target.cSettings ?? []) + [.treatAllWarnings(as: .error)]
        } else {
            target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error)]
        }
    }
}

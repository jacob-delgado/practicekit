// swift-tools-version: 6.2

import PackageDescription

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
        // LAME 3.100's encoder, verbatim (ThirdParty/README.md); its
        // configuration is Config/config.h.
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
                .headerSearchPath("../../Config"),
                .headerSearchPath("libmp3lame"),
                // Never instrumented for coverage. A Debug build of the app's
                // scheme instruments every target, since the scheme's tests
                // gather coverage, then links this C-only library without the
                // profiling runtime: ___llvm_profile_runtime is undefined.
                // Release builds turn coverage off (just build-release). SwiftPM
                // takes unsafeFlags here only because LAME is a local package:
                // one fetched from a repository may not use them.
                .unsafeFlags(["-fno-profile-instr-generate", "-fno-coverage-mapping"]),
            ])
    ]
)

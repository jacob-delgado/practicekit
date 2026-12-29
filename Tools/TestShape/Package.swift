// swift-tools-version: 6.2
// The Arrange-Act-Assert check behind `just lint-testshape` (a development tool,
// never shipped in the app).

import PackageDescription

let package = Package(
    name: "TestShape",
    platforms: [.macOS("27.0")],
    products: [
        .executable(name: "testshape", targets: ["testshape"])
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax.git", exact: "604.0.0")
    ],
    targets: [
        .target(
            name: "TestShapeCore",
            dependencies: [
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
            ]
        ),
        .executableTarget(name: "testshape", dependencies: ["TestShapeCore"]),
        .testTarget(name: "TestShapeCoreTests", dependencies: ["TestShapeCore"]),
    ],
    swiftLanguageModes: [.v6]
)

// On CI (CI=true) a warning fails the build, as in the app's packages
// (Packages/PracticeKit/Package.swift says why it is set here).
if Context.environment["CI"] == "true" {
    for target in package.targets {
        target.swiftSettings = (target.swiftSettings ?? []) + [.treatAllWarnings(as: .error)]
    }
}

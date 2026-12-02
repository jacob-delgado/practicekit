import Foundation
import TestShapeCore

// Usage: testshape <file.swift>...
// Prints one line per test that breaks the Arrange-Act-Assert shape and exits
// 1 if there were any. Non-Swift arguments are ignored, so lefthook can pass
// every staged file.

let paths = CommandLine.arguments.dropFirst().filter { $0.hasSuffix(".swift") }
var violations: [Violation] = []
for path in paths {
    guard let source = try? String(contentsOfFile: path, encoding: .utf8) else {
        FileHandle.standardError.write(Data("testshape: cannot read \(path)\n".utf8))
        exit(2)
    }
    violations += TestShape.check(source: source, path: path)
}

for violation in violations {
    FileHandle.standardError.write(Data("\(violation)\n".utf8))
}
if !violations.isEmpty {
    FileHandle.standardError.write(
        Data("testshape: \(violations.count) test(s) need // Arrange, // Act, // Assert.\n".utf8))
    exit(1)
}

import Foundation
import SwiftData
import Testing

/// How a write reaches its rollback: its work throws, its derived facts
/// are checked first (the debug build's `processPendingChanges()`), or
/// the store refuses its save.
enum ProbePath: String, CaseIterable, Sendable, Codable {
    case workThrew, processed, storeRefused
}

/// What a case of the probe changes before the rollback.
enum ProbeChange: String, CaseIterable, Sendable, Codable {
    /// Book 3 inserted.
    case insert
    /// Book 2 deleted.
    case delete
    /// The shelf deleted, its books with it.
    case deleteShelf
    /// Book 3 inserted, then deleted.
    case insertThenDelete
    /// Book 3 inserted, then the shelf fetched in the same write.
    case insertThenFetch
}

/// One case of the probe: a change and how its write rolls back.
struct ProbeCase: Sendable, Codable, CustomStringConvertible {
    let change: ProbeChange
    let path: ProbePath

    var description: String { "\(change.rawValue) \(path.rawValue)" }

    static let all = ProbeChange.allCases.flatMap { change in
        ProbePath.allCases.map { ProbeCase(change: change, path: $0) }
    }

    /// Runs the case, saying each step's finding as it is made, so a
    /// trap leaves the steps before it.
    @MainActor
    func run(_ say: (String) -> Void) throws {
        let lab = try RollbackLab(books: [1, 2])
        let book: RollbackBook
        switch change {
        case .insert:
            book = RollbackBook(number: 3, shelf: lab.shelf)
            lab.context.insert(book)
        case .delete:
            book = try lab.book(2)
            lab.context.delete(book)
        case .deleteShelf:
            book = try lab.book(1)
            lab.context.delete(lab.shelf)
        case .insertThenDelete:
            book = RollbackBook(number: 3, shelf: lab.shelf)
            lab.context.insert(book)
            lab.context.delete(book)
        case .insertThenFetch:
            book = RollbackBook(number: 3, shelf: lab.shelf)
            lab.context.insert(book)
            try lab.fetchShelf()
            say("held after the write's fetch \(lab.shelf.numbers)")
        }
        switch path {
        case .workThrew: break
        case .processed: lab.context.processPendingChanges()
        case .storeRefused: say("refused \(String(describing: try lab.saveRefused()).prefix(90))")
        }
        let inserted = lab.context.insertedModelsArray.contains { $0 === book }
        let deleted = lab.context.deletedModelsArray.contains { $0 === book }
        let shelfChanged = lab.context.changedModelsArray.contains { $0 === lab.shelf }
        say("book inserted \(inserted) deleted \(deleted); shelf changed \(shelfChanged)")
        say("held before rollback \(lab.shelf.numbers)")
        say("book's shelf before rollback is the shelf: \(book.shelf === lab.shelf)")
        lab.context.rollback()
        say("held after rollback \(lab.shelf.numbers)")
        say("book's shelf after rollback is the shelf: \(book.shelf === lab.shelf)")
        try lab.fetchShelf()
        say("held after fetch \(lab.shelf.numbers)")
        lab.shelf.name = "renamed"
        do {
            try lab.context.save()
            say("rename saved, stored \(try lab.stored()), held \(lab.shelf.numbers)")
        } catch {
            say("rename threw \(String(describing: error).prefix(90))")
        }
    }
}

/// Temporary: what a rollback leaves of a write's deletes and inserts,
/// down each path a write takes to it, noted as warnings, which fail
/// nothing. It goes once CI's macOS 27.0.1 has said.
@MainActor
struct RollbackDeleteProbeTests {
    @Test(arguments: ProbeCase.all)
    func whatARollbackLeaves(_ probe: ProbeCase) async throws {
        // Act
        let lines = try await Self.run(probe)

        // Assert
        #expect(!lines.isEmpty)
        let system = ProcessInfo.processInfo.operatingSystemVersionString
        for line in lines { Issue.record("PROBE \(system) \(probe): \(line)", severity: .warning) }
    }

    /// Runs `probe`, on macOS in a process of its own, as a step may
    /// trap: the process always exits failing, so a trap and a finished
    /// case both pass, and the last line says which it was. The
    /// simulator has no exit tests, so it runs it here.
    private static func run(_ probe: ProbeCase) async throws -> [String] {
        #if os(macOS)
            let result = await #expect(
                processExitsWith: .failure,
                observing: [\.standardOutputContent, \.standardErrorContent]
            ) { [probe = probe as ProbeCase] in
                try await MainActor.run {
                    try probe.run { FileHandle.standardOutput.write(Data(($0 + "\n").utf8)) }
                }
                exit(EXIT_FAILURE)
            }
            guard let result else { return ["did not run"] }
            let printed = String(bytes: result.standardOutputContent, encoding: .utf8) ?? ""
            let errors = String(bytes: result.standardErrorContent, encoding: .utf8) ?? ""
            let fatal =
                errors.split(separator: "\n").first { $0.localizedCaseInsensitiveContains("error") }
                ?? ""
            return printed.split(separator: "\n").map(String.init)
                + ["ended \(result.exitStatus) \(fatal.prefix(300))"]
        #else
            var lines: [String] = []
            try probe.run {
                FileHandle.standardOutput.write(Data(("PROBE-SIM \(probe): \($0)\n").utf8))
                lines.append($0)
            }
            return lines
        #endif
    }
}

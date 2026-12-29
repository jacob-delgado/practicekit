import Foundation
@_spi(JournalInvariants) import Journal
import Testing

/// A journal holding a raw value no case of its enum has: one only a
/// newer PracticeKit writes, as a raw value added raises no version. An
/// open after another build's refuses it as newer, so the window offers
/// Check for Updates, but for the quiz's topics and ranks, which it reads
/// unnamed; and opens every value this build has, and nothing where a
/// column may hold nothing. An open after this build's own counts
/// nothing, as only this build writes under its values.
@MainActor
struct NewerValueTests {
    /// The committed listing, line by line, which `JournalShapeTests`
    /// holds to the journal's shape: read here, as a test's arguments are
    /// made off the main actor, where the shape isn't.
    nonisolated private static let listing: [String] = {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../Shape/journal.shape.txt").standardized
        do {
            return try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
                .map(String.init)
        } catch {
            // None to test: `theColumnsAreTheJournalsStoredEnums` fails.
            return []
        }
    }()

    /// Every column that stores an enum's raw value, as the listing names
    /// them: "enum Goal.kindValue: tempo, streak, time, text".
    nonisolated private static let columns: [String] = listing.compactMap { line in
        guard line.hasPrefix("enum "), let colon = line.firstIndex(of: ":") else { return nil }
        return String(line.dropFirst("enum ".count)[..<colon])
    }

    /// The quiz's topics and ranks, which its bank tunes between versions:
    /// its folds read one they don't name, so it opens.
    nonisolated private static let quizColumns = [
        "QuizAnswer.rank", "QuizDayStanding.best", "QuizDayStanding.topicValue",
    ]

    /// The others, which only a newer PracticeKit fills with a value this
    /// build has no case for.
    nonisolated private static let refusedColumns = columns.filter { !quizColumns.contains($0) }

    /// Those that may hold nothing: "model SongSetup" then
    /// "  rigSwitchingValue: String?".
    nonisolated private static let columnsThatMayHoldNothing: [String] = {
        var model = ""
        var found: [String] = []
        for line in listing {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ": ")
            guard parts.count == 2, parts[1].hasSuffix("?") else { continue }
            let column = "\(model).\(parts[0])"
            if columns.contains(column) { found.append(column) }
        }
        return found
    }()

    /// The model and the column's name, of "Goal.kindValue".
    private static func parts(of column: String) -> (model: String, name: String) {
        let parts = column.split(separator: ".", maxSplits: 1).map(String.init)
        return (parts.first ?? "", parts.last ?? "")
    }

    /// Keeps a journal in `folder` holding a row of every model, its
    /// column `column` holding `filling`, as another build would: its
    /// version file names that build's values.
    private static func keepEveryKindOfRow(
        in folder: TemporaryFolder, filling column: String, with filling: Journal.StoredEnumFilling
    ) throws {
        let journal = try Journal(storage: .folder(folder.journal))
        try journal.know(RowsOfEveryKind.song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try RowsOfEveryKind.practice(in: journal, for: sam)
        let rows = try journal.fill(column, with: filling)
        try #require(rows > 0, "No row of \(parts(of: column).model) holds \(column)")
        try folder.writeVersion(knowing: TemporaryFolder.anotherBuildsValues)
    }

    @Test(arguments: refusedColumns)
    func aValueNoCaseHasIsRefusedAsNewer(column: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Self.keepEveryKindOfRow(in: folder, filling: column, with: .valueNoCaseHas)
        let version = try folder.text(of: "journal.version")

        // Act & Assert
        #expect(throws: Journal.OpenFailure.newer) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try folder.text(of: "journal.version") == version)
        #expect(try folder.asides().isEmpty)
    }

    /// A version file that names no values, as builds before the
    /// fingerprint wrote, is counted as another build's.
    @Test func aValueNoCaseHasIsRefusedWhereTheVersionFileNamesNoValues() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Self.keepEveryKindOfRow(in: folder, filling: "Goal.kindValue", with: .valueNoCaseHas)
        try folder.writeVersion(knowing: nil)
        let version = try folder.text(of: "journal.version")

        // Act & Assert
        #expect(throws: Journal.OpenFailure.newer) {
            try Journal(storage: .folder(folder.journal))
        }
        #expect(try folder.text(of: "journal.version") == version)
        #expect(try folder.asides().isEmpty)
    }

    /// Only this build keeps rows under its values, and it writes only
    /// values it has, so the open counts nothing: one put there past its
    /// checks opens.
    @Test func anOpenAfterThisBuildsOwnCountsNothing() throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Self.keepEveryKindOfRow(in: folder, filling: "Goal.kindValue", with: .valueNoCaseHas)
        try folder.writeVersion(knowing: Journal.knownValuesFingerprint)

        // Act
        let reopened = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(try reopened.rowCounts()["Goal", default: 0] > 0)
    }

    @Test(arguments: quizColumns)
    func aQuizValueNoCaseHasOpens(column: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Self.keepEveryKindOfRow(in: folder, filling: column, with: .valueNoCaseHas)

        // Act
        let reopened = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(try reopened.rowCounts()[Self.parts(of: column).model, default: 0] > 0)
    }

    @Test(arguments: columnsThatMayHoldNothing)
    func aColumnHoldingNothingOpens(column: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        try Self.keepEveryKindOfRow(in: folder, filling: column, with: .nothing)

        // Act
        let reopened = try Journal(storage: .folder(folder.journal))

        // Assert
        #expect(try reopened.rowCounts()[Self.parts(of: column).model, default: 0] > 0)
    }

    @Test(arguments: columns)
    func everyValueTheColumnMayHoldOpens(column: String) throws {
        // Arrange
        let folder = try TemporaryFolder()
        let values = try #require(Journal.shape.rawValues[column]).count
        try Self.keepEveryKindOfRow(in: folder, filling: column, with: .value(at: 0))

        // Act & Assert: each value kept, as another build would, then the
        // journal opened again
        for index in 1..<values {
            let journal = try Journal(storage: .folder(folder.journal))
            #expect(try journal.fill(column, with: .value(at: index)) > 0)
            try folder.writeVersion(knowing: TemporaryFolder.anotherBuildsValues)
        }
        let reopened = try Journal(storage: .folder(folder.journal))
        #expect(try reopened.rowCounts()[Self.parts(of: column).model, default: 0] > 0)
    }

    @Test func theColumnsAreTheJournalsStoredEnums() {
        // Act
        let columns = Journal.shape.rawValues.keys.sorted()

        // Assert: else the tests above would have none, or too few, to test
        #expect(Self.columns.sorted() == columns)
        #expect(Set(Self.quizColumns).isSubset(of: columns))
        #expect(Self.columnsThatMayHoldNothing.contains("SongSetup.rigSwitchingValue"))
        #expect(!Self.columnsThatMayHoldNothing.contains("Person.roleValue"))
    }
}

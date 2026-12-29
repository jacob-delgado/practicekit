import Foundation
import Journal
import SwiftData
import Testing

/// The journal's shape, listed: its models, their columns, relationships
/// and indexes, which the fingerprint hashes, and the notes beside them
/// (who owns a model, a relationship's delete rule, a stored enum's raw
/// values), which it doesn't. A store keeps its layout, never a note, so
/// only a change of layout may set a journal aside.
@MainActor
struct JournalShapeTests {
    private static let folder = URL(filePath: #filePath).deletingLastPathComponent()
    private static let committed = folder.appending(path: "journal.shape.txt")
    private static let versions = folder.appending(path: "journal.versions.txt")
    private static let dataModel = folder.appending(path: "../../../../../docs/data-model.md")
        .standardized

    @Test func theCommittedListingIsTheJournalsShape() throws {
        // Arrange: `just journal-shape` writes the listing instead
        let listing = Journal.shape.listing
        if ProcessInfo.processInfo.environment["JOURNAL_SHAPE_WRITE"] == "1" {
            try listing.write(to: Self.committed, atomically: true, encoding: .utf8)
        }

        // Act
        let committed = try String(contentsOf: Self.committed, encoding: .utf8)

        // Assert: run `just journal-shape` after a change of shape
        #expect(committed == listing)
    }

    @Test func everyModelSaysWhoOwnsIt() {
        // Act
        let models = Journal.shape.lines.filter { $0.hasPrefix("model ") }
        let owned = Journal.shape.lines.filter { $0.hasPrefix("  -- owner: ") }

        // Assert
        #expect(!models.isEmpty)
        #expect(owned.count == models.count)
    }

    @Test func everyModelHasAHeadingInTheDataModel() throws {
        // Arrange
        let document = try String(contentsOf: Self.dataModel, encoding: .utf8)
        let headings = Set(
            document.split(separator: "\n").filter { $0.hasPrefix("### ") }.map {
                $0.dropFirst(4).trimmingCharacters(in: CharacterSet(charactersIn: "`"))
            })

        // Act
        let models = Journal.shape.lines.filter { $0.hasPrefix("model ") }.map {
            String($0.dropFirst("model ".count))
        }

        // Assert
        #expect(models.filter { !headings.contains($0) } == [])
    }

    @Test func aStoredEnumListsItsRawValues() {
        // Act
        let lines = Journal.shape.lines.filter { $0.hasPrefix("enum ") }

        // Assert
        #expect(lines.contains("enum Person.roleValue: student, teacher"))
    }

    /// A column that keeps an Int raw value lists each with its case, so
    /// a case renumbered, or two swapped, is a raw value lost, as a
    /// string's renamed is: a rank kept as 2 would read back another.
    @Test(arguments: ["QuizAnswer.rank", "QuizDayStanding.best"])
    func aStoredRankListsEachValueWithItsCase(_ column: String) {
        // Act
        let lines = Journal.shape.lines.filter { $0.hasPrefix("enum \(column):") }

        // Assert
        #expect(
            lines == [
                "enum \(column): 1=beginner, 2=developing, 3=intermediate, 4=advanced, 5=expert"
            ])
    }

    /// An Int raw value renumbered at a version leaves its entry out of
    /// date, as a string's renamed does.
    @Test func aRenumberedRawValueLeavesItsEntryOutOfDate() {
        // Arrange
        let record = JournalVersions().recording(
            JournalShape(schema: Self.plain, version: 1, enums: [.init("Tune.level", Level.self)]))
        let renumbered = JournalShape(
            schema: Self.plain, version: 1, enums: [.init("Tune.level", RenumberedLevel.self)])

        // Act
        let problems = record.problems(with: renumbered)

        // Assert
        #expect(problems == [.outOfDate(version: 1)])
    }

    /// A column that keeps an enum's raw value is named for it, `…Value`,
    /// a string or a number, and every such column lists its enum's
    /// values, so one left out of `storedEnumColumns`, whose raw value
    /// renamed would then go unseen by the version rule and the open's
    /// check, is found. A day's number (`dayValue`, `lastDayValue`) is a
    /// count, not an enum's raw value.
    @Test func everyColumnOfAnEnumsRawValueListsItsValues() {
        // Arrange
        let listed = Set(
            Journal.shape.lines.filter { $0.hasPrefix("enum ") }
                .compactMap {
                    $0.dropFirst("enum ".count).split(separator: ":").first.map(String.init)
                })

        // Act
        let left = Self.columnsOfRawValues(in: Journal.shape).filter { !listed.contains($0) }

        // Assert
        #expect(left == [])
    }

    /// The columns of `shape`, as "Model.column", named `…Value` and
    /// keeping a string or a number other than a day's: an enum's raw
    /// value.
    private static func columnsOfRawValues(in shape: JournalShape) -> [String] {
        var model = ""
        var found: [String] = []
        for line in shape.lines {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            guard line.hasPrefix("  "), !line.hasPrefix("  --") else { continue }
            let parts = line.dropFirst(2).split(separator: ": ", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].hasSuffix("Value"),
                !parts[0].hasSuffix("dayValue"), !parts[0].hasSuffix("DayValue"),
                ["String", "Int"].contains(
                    parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "?")))
            else { continue }
            found.append("\(model).\(parts[0])")
        }
        return found
    }

    /// A column of a struct SwiftData encodes is listed by the struct's
    /// name alone, so a change inside it would leave the fingerprint, and
    /// the journal would meet a store it can't read rather than start
    /// fresh: such a column is found.
    @Test func aColumnOfAStructIsFound() {
        // Arrange
        let shape = JournalShape(
            schema: Schema([Encoded.Tune.self, Encoded.Take.self]), version: 1)

        // Act
        let found = Self.columnsNotPlain(in: shape)

        // Assert
        #expect(found == ["Tune.span"])
    }

    /// Every column of the journal is a plain value, optional or in an
    /// array, whose every change the fingerprint sees.
    @Test func everyColumnIsAPlainValue() {
        // Act
        let found = Self.columnsNotPlain(in: Journal.shape)

        // Assert
        #expect(found == [])
    }

    /// The values SwiftData stores as they are.
    private static let plainTypes: Set<String> = [
        "Bool", "Int", "Int64", "Double", "Float", "String", "Date", "UUID", "Data", "URL",
    ]

    /// The columns of `shape`, as "Model.column", whose type is no plain
    /// value, optional or in an array.
    private static func columnsNotPlain(in shape: JournalShape) -> [String] {
        var model = ""
        var found: [String] = []
        for line in shape.lines {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            guard line.hasPrefix("  "), !line.hasPrefix("  --"), !line.contains(" -> "),
                !line.hasPrefix("  unique: "), !line.hasPrefix("  index: ")
            else { continue }
            let parts = line.dropFirst(2).split(separator: ": ", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            let type = parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "[]?"))
            if !plainTypes.contains(type) { found.append("\(model).\(parts[0])") }
        }
        return found
    }

    @Test func aNoteChangedLeavesTheFingerprint() {
        // Arrange
        let schema = Schema([Plain.Tune.self, Plain.Take.self])
        let student = JournalShape(schema: schema, version: 1, owners: ["Tune": .personsOwn])

        // Act
        let mac = JournalShape(schema: schema, version: 1, owners: ["Tune": .macsRecord])

        // Assert
        #expect(mac.listing != student.listing)
        #expect(mac.fingerprint == student.fingerprint)
    }

    @Test func aDeleteRuleChangedLeavesTheFingerprint() {
        // Arrange
        let cascade = JournalShape(schema: Schema([Plain.Tune.self, Plain.Take.self]), version: 1)

        // Act
        let nullify = JournalShape(
            schema: Schema([Nullify.Tune.self, Nullify.Take.self]), version: 1)

        // Assert
        #expect(nullify.listing != cascade.listing)
        #expect(nullify.fingerprint == cascade.fingerprint)
    }

    @Test func eachChangeOfLayoutChangesTheFingerprint() {
        // Arrange
        let shapes = [
            Schema([Plain.Tune.self, Plain.Take.self]),
            Schema([Column.Tune.self, Column.Take.self]),
            Schema([Indexed.Tune.self, Indexed.Take.self]),
            Schema([OptionalSeconds.Tune.self, OptionalSeconds.Take.self]),
            Schema([OneWay.Tune.self, OneWay.Take.self]),
        ]

        // Act
        let fingerprints = shapes.map { JournalShape(schema: $0, version: 1).fingerprint }

        // Assert
        #expect(Set(fingerprints).count == shapes.count)
    }

    @Test func theFingerprintIsTheSameInEveryProcess() {
        // Arrange: Swift seeds a set's order afresh in each process
        let schema = Schema([Plain.Tune.self, Plain.Take.self])

        // Act
        let shape = JournalShape(schema: schema, version: 1)

        // Assert: the SHA-256 of its four layout lines under its two models
        #expect(
            shape.fingerprint == "732069f080f62183a639198134d7ea5c44cf2e0ab6832d584cb4ff0c79701db2")
    }

    @Test func theVersionIsNotLayout() {
        // Arrange
        let schema = Schema([Plain.Tune.self, Plain.Take.self])

        // Act
        let first = JournalShape(schema: schema, version: 1)
        let second = JournalShape(schema: schema, version: 2)

        // Assert
        #expect(first.listing != second.listing)
        #expect(first.fingerprint == second.fingerprint)
    }

    /// The record's newest entry is the journal's version, with its
    /// layout's fingerprint and its raw values, as `just journal-shape`
    /// writes it; each version follows the one before by one. Once a
    /// version is on main, scripts/check-journal-versions.sh keeps its
    /// entry as it landed.
    @Test func theRecordOfVersionsEndsAtTheJournalsShape() throws {
        // Arrange: `just journal-shape` records a raised version, and
        // rewrites the newest
        let shape = Journal.shape
        var record = try JournalVersions(
            parsing: String(contentsOf: Self.versions, encoding: .utf8))
        if ProcessInfo.processInfo.environment["JOURNAL_SHAPE_WRITE"] == "1" {
            let recorded = record.recording(shape)
            if recorded != record {
                try recorded.text.write(to: Self.versions, atomically: true, encoding: .utf8)
                record = recorded
            }
        }

        // Act
        let problems = record.problems(with: shape)

        // Assert: each problem says what to do, as `just journal-shape`
        // shows it
        #expect(problems.map(\.description) == [])
    }

    /// On a branch the newest entry follows the code: a change at its
    /// version, of layout or of raw values, leaves it out of date.
    @Test(arguments: Change.allCases)
    func aChangeAtTheNewestVersionLeavesItsEntryOutOfDate(_ change: Change) {
        // Arrange
        let record = JournalVersions().recording(Self.tunes(Self.plain, version: 1))
            .recording(Self.tunes(Self.plain, version: 2))

        // Act
        let problems = record.problems(with: Self.tunes(change, version: 2))

        // Assert
        #expect(problems == [.outOfDate(version: 2)])
    }

    /// Recording a change at the newest version rewrites its entry, and
    /// leaves the entries before it as they were.
    @Test(arguments: Change.allCases)
    func aChangeAtTheNewestVersionIsRecordedOverItsEntry(_ change: Change) {
        // Arrange
        let record = JournalVersions().recording(Self.tunes(Self.plain, version: 1))
            .recording(Self.tunes(Self.plain, version: 2))
        let changed = Self.tunes(change, version: 2)

        // Act
        let recorded = record.recording(changed)

        // Assert
        #expect(recorded.entries == [record.entries[0], JournalVersions.Entry(changed)])
        #expect(recorded.problems(with: changed) == [])
    }

    @Test func aRaisedVersionIsRecordedAfterTheNewest() {
        // Arrange
        let record = JournalVersions().recording(Self.tunes(Self.plain, version: 1))
        let raised = Self.tunes(Self.column, version: 2, moods: RenamedMood.self)

        // Act
        let recorded = record.recording(raised)

        // Assert: the first as it was, and no problem
        #expect(recorded.entries.map(\.version) == [1, 2])
        #expect(recorded.entries.first == record.entries.first)
        #expect(recorded.problems(with: raised) == [])
    }

    /// Versions go up by one, in the record and to the journal's: one
    /// skipped, or gone down, is found, and never recorded.
    @Test(arguments: [
        ([1, 3], 3, [JournalVersions.Problem.skipped(to: 3, after: 1)]),
        ([1, 2, 2], 2, [.wentDown(to: 2, after: 2)]),
        ([1], 3, [.skipped(to: 3, after: 1)]),
        ([1, 2], 1, [.wentDown(to: 1, after: 2)]),
    ])
    func aVersionSkippedOrGoneDownIsFound(
        recorded: [Int], version: Int, found: [JournalVersions.Problem]
    ) {
        // Arrange
        let record = JournalVersions(
            recorded.map { JournalVersions.Entry(Self.tunes(Self.plain, version: $0)) })
        let shape = Self.tunes(Self.plain, version: version)

        // Act
        let problems = record.recording(shape).problems(with: shape)

        // Assert
        #expect(problems == found)
    }

    @Test func aRecordReadsBackAsWritten() throws {
        // Arrange
        let record = JournalVersions().recording(Self.tunes(Self.plain, version: 1))
            .recording(Self.tunes(Self.column, version: 2, moods: MoreMoods.self))

        // Act
        let read = try JournalVersions(parsing: record.text)

        // Assert
        #expect(read.entries.map(\.version) == [1, 2])
        #expect(read == record)
    }

    @Test func aRecordWithALineItCantReadIsRefused() {
        // Act & Assert: the line it couldn't read
        let refusal = #expect(throws: JournalVersions.Unreadable.self) {
            try JournalVersions(parsing: "version 1\nfingerprint\n")
        }
        #expect(refusal?.line == 2)
    }

    /// The plain tune and its takes, and the tune with a column more.
    private static var plain: Schema { Schema([Plain.Tune.self, Plain.Take.self]) }
    private static var column: Schema { Schema([Column.Tune.self, Column.Take.self]) }

    /// A change of the plain tunes at a version: a column more, a raw
    /// value renamed, or one added.
    enum Change: CaseIterable, Sendable {
        case layout, renamedRawValue, addedRawValue
    }

    /// The plain tunes at `version`, changed as `change` says.
    private static func tunes(_ change: Change, version: Int) -> JournalShape {
        switch change {
        case .layout: tunes(column, version: version)
        case .renamedRawValue: tunes(plain, version: version, moods: RenamedMood.self)
        case .addedRawValue: tunes(plain, version: version, moods: MoreMoods.self)
        }
    }

    /// `schema` at `version`, keeping a tune's mood as `Mood` names it.
    private static func tunes(_ schema: Schema, version: Int) -> JournalShape {
        tunes(schema, version: version, moods: Mood.self)
    }

    /// `schema` at `version`, keeping a tune's mood as one of `moods`.
    private static func tunes<Moods: CaseIterable & RawRepresentable>(
        _ schema: Schema, version: Int, moods: Moods.Type
    ) -> JournalShape where Moods.RawValue == String {
        JournalShape(schema: schema, version: version, enums: [.init("Tune.moodValue", moods)])
    }
}

/// A tune's mood, as a column would keep its raw value; then with one
/// renamed, and with one more.
private enum Mood: String, CaseIterable { case calm, wild }
private enum RenamedMood: String, CaseIterable { case calm, fierce }
private enum MoreMoods: String, CaseIterable { case calm, wild, sad }

/// A tune's level, kept as a number; then with its numbers moved up one.
private enum Level: Int, CaseIterable { case easy = 1, hard = 2 }
private enum RenumberedLevel: Int, CaseIterable { case easy = 2, hard = 3 }

// Seven small shapes, each a tune and its takes, differing from the plain
// one in one way.

private enum Encoded {
    struct Span: Codable {
        var start = 0.0
        var end = 0.0
    }

    @Model final class Tune {
        var title = ""
        var span = Span()
        @Relationship(deleteRule: .cascade, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

private enum Plain {
    @Model final class Tune {
        var title = ""
        @Relationship(deleteRule: .cascade, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

private enum Nullify {
    @Model final class Tune {
        var title = ""
        @Relationship(deleteRule: .nullify, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

private enum Column {
    @Model final class Tune {
        var title = ""
        var key = ""
        @Relationship(deleteRule: .cascade, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

private enum Indexed {
    @Model final class Tune {
        #Index<Tune>([\.title])
        var title = ""
        @Relationship(deleteRule: .cascade, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

private enum OptionalSeconds {
    @Model final class Tune {
        var title = ""
        @Relationship(deleteRule: .cascade, inverse: \Take.tune) var takes: [Take]? = []
        init() {}
    }

    @Model final class Take {
        var seconds: Double?
        var tune: Tune?
        init() {}
    }
}

private enum OneWay {
    @Model final class Tune {
        var title = ""
        init() {}
    }

    @Model final class Take {
        var seconds = 0.0
        var tune: Tune?
        init() {}
    }
}

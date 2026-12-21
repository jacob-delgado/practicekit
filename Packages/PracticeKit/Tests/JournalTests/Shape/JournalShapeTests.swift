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

    /// A column that keeps an enum's raw value is named for it, `…Value`,
    /// a string, and every such column lists its enum's values, so one
    /// left out of `storedEnums`, whose raw value renamed would then go
    /// unseen by the version rule, is found.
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
    /// keeping a string: an enum's raw value.
    private static func columnsOfRawValues(in shape: JournalShape) -> [String] {
        var model = ""
        var found: [String] = []
        for line in shape.lines {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            guard line.hasPrefix("  "), !line.hasPrefix("  --") else { continue }
            let parts = line.dropFirst(2).split(separator: ": ", maxSplits: 1).map(String.init)
            guard parts.count == 2, parts[0].hasSuffix("Value"),
                parts[1].trimmingCharacters(in: CharacterSet(charactersIn: "?")) == "String"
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
}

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

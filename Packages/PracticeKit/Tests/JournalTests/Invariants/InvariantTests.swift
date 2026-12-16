import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// The journal's rules, each a fetch: every one-way link has a rule that
/// finds a row whose parent isn't there, and every rule has a line in
/// `docs/data-model.md`.
@MainActor
struct InvariantTests {
    private static let shapeListing = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../Shape/journal.shape.txt").standardized
    private static let dataModel = URL(filePath: #filePath).deletingLastPathComponent()
        .appending(path: "../../../../../docs/data-model.md").standardized

    @Test func everyOneWayLinkOfTheListingIsListedOnce() throws {
        // Arrange: "model Goal" then "  person -> Person, to-one, one way, required"
        var model = ""
        var listed: [String] = []
        for line in try String(contentsOf: Self.shapeListing, encoding: .utf8).split(
            separator: "\n")
        {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            guard line.contains(", one way,") else { continue }
            let link = line.trimmingCharacters(in: .whitespaces).split(separator: ",")[0]
            listed.append("\(model).\(link)")
        }

        // Act
        let declared = Journal.oneWayLinkNames

        // Assert
        #expect(!listed.isEmpty)
        #expect(declared.sorted() == listed.sorted())
    }

    @Test func everyRuleHasALineInTheDataModel() throws {
        // Arrange
        let document = try String(contentsOf: Self.dataModel, encoding: .utf8)
        let heading = try #require(document.firstRange(of: "## Rules a journal keeps"))
        let rest = document[heading.upperBound...]
        let section = rest.firstRange(of: "\n## ").map { rest[..<$0.lowerBound] } ?? rest

        // Act
        let names = Journal.invariantRuleNames

        // Assert
        #expect(names.count == Set(names).count)
        #expect(names.filter { !section.contains("`\($0)`") } == [])
    }

    @Test func anEmptyJournalHoldsTogether() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        try journal.addPerson(named: "Sam", role: .student)

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations == [])
    }

    @Test func rowsOfAPersonDeletedBehindTheJournalsBackDangle() throws {
        // Arrange: Sam's goal and play time, and Sam deleted from another
        // context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal("Verse", kind: .text, source: .person, for: sam, on: .now)
        try journal.recordPlay(of: nil, for: sam, from: .now, seconds: 60)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let samID = sam.id
        try other.delete(model: Person.self, where: #Predicate { $0.id == samID })
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["link Goal.person", "link PlayTime.person"])
        #expect(violations.map(\.rows) == [1, 1])
    }

    @Test func eachWayAGoalsAimBreaksIsCountedOnce() throws {
        // Arrange: from another context, which no journal write would do, a
        // text goal given a number, a tempo goal's number taken away, and a
        // goal on a song made a text goal
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let song = SongID()
        let words = try journal.addGoal("Verse", kind: .text, source: .person, for: sam, on: .now)
        let tempo = try journal.addGoal(
            "At 90 BPM", kind: .tempo, target: 90, source: .person, for: sam, on: .now)
        let onSong = try journal.addGoal(
            "Clean 5 in a row", kind: .streak, target: 5, item: .song(song), source: .person,
            for: sam, on: .now)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let goals = try other.fetch(FetchDescriptor<Goal>())
        let ids = (words: words.id, tempo: tempo.id, onSong: onSong.id)
        for goal in goals {
            switch goal.id {
            case ids.words: goal.target = 90
            case ids.tempo: goal.target = nil
            case ids.onSong:
                goal.kindValue = Goal.Kind.text.rawValue
                goal.target = nil
            default: break
            }
        }
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face Goal.aim"])
        #expect(violations.map(\.rows) == [3])
    }
}

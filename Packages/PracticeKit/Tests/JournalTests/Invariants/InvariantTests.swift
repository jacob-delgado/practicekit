import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import SwiftData
import Testing

/// A song's chorus, as the journal keeps it.
private let chorus = SongSection(name: "Chorus", start: 30, end: 45)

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

    /// A child's link to the parent that holds it in a to-many is
    /// required: an entry its setlist let go would group with the other
    /// orphans under nil, where no rule finds it.
    @Test func everyChildLinkToItsParentIsRequired() throws {
        // Arrange: "model Setlist" then "  entries -> SetlistEntry, to-many, inverse setlist"
        var model = ""
        var toMany: Set<String> = []
        var parentSides: [String: String] = [:]
        var required: Set<String> = []
        for line in try String(contentsOf: Self.shapeListing, encoding: .utf8).split(
            separator: "\n")
        {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ", ")
            guard parts.count >= 3, parts[0].contains(" -> "), parts[2].hasPrefix("inverse ")
            else { continue }
            let name = parts[0].split(separator: " -> ")
            let link = "\(model).\(name[0])"
            if parts[1] == "to-many" { toMany.insert(link) }
            if parts[1] == "to-one" {
                parentSides[link] = "\(name[1]).\(parts[2].dropFirst("inverse ".count))"
                if parts.last == "required" { required.insert(link) }
            }
        }

        // Act
        let children = parentSides.filter { toMany.contains($0.value) }.keys

        // Assert
        #expect(!children.isEmpty)
        #expect(children.filter { !required.contains($0) }.sorted() == [])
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

    /// A Debug launch checks the rules that count rows as the journal
    /// opens, and leaves to tests those that walk a history row by row
    /// (an order, a section's song, a chord's spelling), seconds on a
    /// decade of practice.
    @Test func theRulesWalkingHistoryRowByRowAreLeftOutAtOpen() {
        // Act
        let atOpen = Set(Journal.openingInvariantRuleNames)

        // Assert
        let walking = Journal.invariantRuleNames.filter {
            $0.hasPrefix("order ") || $0.hasPrefix("position ") || $0.hasPrefix("song ")
                || $0.hasSuffix(".chord")
        }
        #expect(!walking.isEmpty)
        #expect(atOpen.isDisjoint(with: walking))
        #expect(atOpen.union(walking) == Set(Journal.invariantRuleNames))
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

    /// The journal keeps a rating where it is told to; a run through kept
    /// for a step that isn't a review's is the app's mistake, found here.
    @Test func aRunThroughKeptForASongStepIsFound() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: .now)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 90), in: step,
            at: session.startedAt + 60)

        // Act
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, ending: .clean), ofRunAt: session.startedAt + 60,
            in: step)

        // Assert
        let violations = try journal.invariantViolations()
        #expect(violations.map(\.rule) == ["face RunThroughRecord.rep"])
    }

    @Test func aSessionPlannedWithEveryItemAStepTakesHoldsTogether() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let (song, reviewed) = (SongID(), SongID())
        try journal.know(song, reviewed)
        let verse = try journal.section("Verse", of: song)
        let plans: [SessionStep.Plan] = [
            .init(step: .warmUp, minutes: 3, exerciseID: "fingerOrder-2-1-3-4"),
            .init(step: .coldRun, minutes: 2, item: .section(id: verse)),
            .init(step: .scaleFromMemory, minutes: 4, item: .scale(id: "5-major-3")),
            .init(step: .chordChanges, minutes: 3, item: .change(id: "G→C")),
            .init(step: .review, minutes: 5, item: .song(reviewed)),
        ]

        // Act
        try journal.startSession(for: sam, song: song, steps: plans, at: .now)

        // Assert
        let broken = try journal.invariantViolations().map(\.rule)
        #expect(broken == [])
    }

    @Test func rowsOfAPersonDeletedBehindTheJournalsBackDangle() throws {
        // Arrange: Sam's goal and play time, and Sam deleted from another
        // context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        try journal.addGoal(.words("Verse"), source: .person, for: sam, on: .now)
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

    /// Each aim a reviewer can suggest is kept as the suggestion's face
    /// allows, and so is the goal accepting it makes.
    @Test(arguments: [
        Goal.Aim.words("Verse by heart"),
        .tempo(.speed(0.9), on: .section(id: chorus.id)),
        .streak(count: 5, on: .scale(id: "a-minor-1")), .minutes(20),
    ])
    func everyAimSuggestedKeepsItsFaces(aim: Goal.Aim) throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let song = SongID()
        try journal.know(song)
        try journal.section(chorus, of: song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.receive(
            ReportSuggestion.Incoming(
                replyItemID: UUID(), author: "Ms. Lee",
                proposal: .goal(aim, dueBy: DayNumber(.now, in: .current))),
            for: sam, sentAt: .now)
        let suggestion = try #require(try journal.pendingSuggestions(for: sam).first)

        // Act
        try journal.accept(suggestion, for: sam)

        // Assert
        #expect(suggestion.aim == aim)
        #expect(try journal.goals(for: sam, on: .now).map(\.aim) == [aim])
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }
}

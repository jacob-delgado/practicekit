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

    /// Every link back to the row that holds it in a list, never nil, is
    /// a child row's, and each such list cascades: a write rolled back
    /// reads a child row's parent through that link and fetches it, and
    /// on macOS 27.0.x the rollback leaves such a row in its parent's
    /// list until then.
    @Test func everyRequiredLinkBackIsAChildRowsWhoseListCascades() throws {
        // Arrange: "model RepRecord" then "  step -> SessionStep, to-one, inverse reps, required"
        var model = ""
        var listed: [String] = []
        for line in try String(contentsOf: Self.shapeListing, encoding: .utf8).split(
            separator: "\n")
        {
            if line.hasPrefix("model ") { model = String(line.dropFirst("model ".count)) }
            let parts = line.trimmingCharacters(in: .whitespaces).split(separator: ", ")
            if parts.count == 4, parts[1] == "to-one", parts[2].hasPrefix("inverse "),
                parts[3] == "required"
            {
                listed.append("\(model).\(parts[0].split(separator: " -> ")[0])")
            }
        }

        // Act
        let declared = Journal.childRowLinks

        // Assert
        #expect(!listed.isEmpty)
        #expect(declared.map(\.link).sorted() == listed.sorted())
        #expect(declared.filter { !$0.cascades }.map(\.link) == [])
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
    /// (an order, a section's song, a chord's spelling, a session's day,
    /// a day summary folded afresh), seconds on a decade of practice.
    @Test func theRulesWalkingHistoryRowByRowAreLeftOutAtOpen() {
        // Act
        let atOpen = Set(Journal.openingInvariantRuleNames)

        // Assert
        let walking = Journal.invariantRuleNames.filter {
            $0.hasPrefix("order ") || $0.hasPrefix("position ") || $0.hasPrefix("song ")
                || $0.hasPrefix("day ") || $0.hasPrefix("derived ") || $0.hasSuffix(".chord")
        }
        #expect(!walking.isEmpty)
        #expect(atOpen.isDisjoint(with: walking))
        #expect(atOpen.union(walking) == Set(Journal.invariantRuleNames))
    }

    @Test func anEmptyJournalHoldsTogether() throws {
        // Arrange
        let journal = try Journal.inMemory()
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
        let song = SongID()
        let journal = try Journal.uncheckedInMemory(knowing: song)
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

    /// A review moved to another song once its runs were played is left
    /// on no song (``Journal/change(stepAt:of:to:)``): its runs keep the
    /// part of the song they were played over.
    @Test func aReviewLeftOnNoSongKeepsThePartItsRunsWerePlayedOver() throws {
        // Arrange: Sam's review of Song B's bridge, in a session on Song A
        let journal = try Journal.inMemory()
        let (song, reviewed) = (SongID(), SongID())
        try journal.know(song, reviewed)
        let bridge = try journal.section("Bridge", of: reviewed)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: song,
            steps: [SessionStep.Plan(step: .review, minutes: 10, item: .song(reviewed))], at: .now)
        let review = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 90),
            covering: .section(id: bridge, name: "Bridge"),
            over: RepLoop(seconds: 0...10, leeway: 1), in: review, at: session.startedAt + 60)
        let part = ReviewRun.Part(id: bridge, name: "Bridge")
        try journal.keepRunThrough(
            ReviewRun.Rating(kind: .review, part: part, ending: .stopped, slippedIn: part),
            ofRunAt: session.startedAt + 60, in: review)

        // Act
        try journal.change(stepAt: 0, of: session, to: .song(song))

        // Assert
        let broken = try journal.invariantViolations().map(\.rule)
        #expect(broken == [])
        #expect(review.orderedReps.map(\.coverage) == [.section(id: bridge, name: "Bridge")])
    }

    /// A session's day, and a play's, is one its start falls on
    /// somewhere, from UTC-12 to UTC+14. One kept by a calendar in a time
    /// zone no place keeps, the app's mistake, is found here.
    @Test(arguments: [(-12, 11, false), (14, 11, false), (18, 8, true), (-18, 16, true)])
    func aDayItsStartFallsOnNowhereIsFound(
        hoursFromGMT: Int, hourInGMT: Int, isFound: Bool
    ) throws {
        // Arrange: a calendar that many hours from GMT, that hour on 2026-12-04 in GMT
        let journal = try Journal.uncheckedInMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: hoursFromGMT * 3_600))
        let moment = Date(timeIntervalSince1970: 1_796_342_400 + Double(hourInGMT * 3_600))

        // Act
        _ = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: moment, calendar: calendar)
        try journal.recordPlay(of: song, for: sam, from: moment, seconds: 60, calendar: calendar)

        // Assert
        let broken = try journal.invariantViolations().map(\.rule)
        #expect(
            broken == (isFound ? ["day PracticeSession.dayValue", "day PlayTime.dayValue"] : []))
    }

    /// The rows of someone being removed are on their way out: their days
    /// aren't checked.
    @Test func theDaysOfSomeoneBeingRemovedAreLeftOut() throws {
        // Arrange: Sam's session and play kept by a calendar at UTC+18
        let journal = try Journal.uncheckedInMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addPerson(named: "Alex", role: .student)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 18 * 3_600))
        let moment = Date(timeIntervalSince1970: 1_796_342_400 + 8 * 3_600)
        _ = try journal.startSession(
            for: sam, song: song, steps: [(.song, 10)], at: moment, calendar: calendar)
        try journal.recordPlay(of: song, for: sam, from: moment, seconds: 60, calendar: calendar)

        // Act
        try journal.beginRemoving(sam)

        // Assert
        #expect(try journal.invariantViolations().map(\.rule) == [])
    }

    @Test func aSessionPlannedWithEveryItemAStepTakesHoldsTogether() throws {
        // Arrange
        let journal = try Journal.inMemory()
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

    @Test func aSongInCanPlayWithoutTheDateItCameIsFound() throws {
        // Arrange: Sam's song Able to Play, and the date it came cleared
        // from another context, which no journal write would do
        let folder = try TemporaryFolder()
        let journal = try Journal(storage: .folder(folder.journal))
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.setStatus(.ableToPlay, of: song, for: sam)
        let other = ModelContext(
            try ModelContainer(
                for: Journal.schema,
                configurations: ModelConfiguration(url: folder.file("journal.store"))))
        let progress = try #require(try other.fetch(FetchDescriptor<SongProgress>()).first)
        progress.setValue(forKey: \.cameIntoCanPlayAt, to: nil)
        try other.save()

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face SongProgress.cameIntoCanPlayAt"])
    }

    @Test func aTakeKeptInAKeyBeyondAnOctaveIsFound() throws {
        // Arrange: a take in a Key no Key control offers, as a damaged
        // row might hold
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addTake(
            TakeFacts(
                sourceStartStemFrame: 0, speed: 1, pitch: PlayedPitch(keyShift: .up(13)),
                recordedAt: .now),
            of: song, recordedBy: sam)

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face TakeRecord.key"])
    }

    /// A pull Match Your Tuner never makes: cents written as semitones,
    /// a semitone or more, or less than a tuner hears.
    @Test(arguments: [17, -1, 0.01])
    func aTakePulledAsTheTunerNeverPullsIsFound(semitones: Double) throws {
        // Arrange
        let journal = try Journal.inMemory()
        let song = SongID()
        try journal.know(song)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try journal.addTake(
            TakeFacts(
                sourceStartStemFrame: 0, speed: 1,
                pitch: PlayedPitch(keyShift: .none, tuningCorrectionSemitones: semitones),
                recordedAt: .now),
            of: song, recordedBy: sam)

        // Act
        let violations = try journal.invariantViolations()

        // Assert
        #expect(violations.map(\.rule) == ["face TakeRecord.tuning"])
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
        let journal = try Journal.inMemory()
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

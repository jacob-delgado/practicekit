import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// A reviewer's suggested goal of one of Today's kinds, taken back into
/// the person's journal and accepted there.
/// Basket Case, the song Sam practiced.
private let basketCase = SongID()
/// Another song titled Basket Case: a cover of it.
private let basketCaseCover = SongID()
/// The library holding Basket Case.
private let library = [(id: basketCase, title: "Basket Case")]

@MainActor
struct ReplyGoalTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    private static let nextMonday = monday + 7 * 86_400

    /// A journal with Sam's session on Monday, on Basket Case.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, song: basketCase, steps: [(.song, 10)], at: monday)
        try journal.finish(session, at: monday + 600, pausedSeconds: 0)
        return (journal, sam)
    }

    /// `goal`, suggested in a reply to Sam's week, taken in with the
    /// library's `songs` and accepted; the goals it leaves on its day.
    private static func accept(
        _ goal: PracticeReport.SuggestedGoal, songs: [(id: SongID, title: String)]
    ) throws -> (Journal, [Goal]) {
        let (journal, sam) = try journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: week).reply(
            by: "Ms. Lee")
        reply.suggestedGoals = [goal]
        try reply.takeIn(to: journal, songs: songs)
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.accept(suggestion, for: sam, at: monday)
        }
        return (journal, try journal.goals(for: sam, on: goal.day))
    }

    @Test(arguments: [
        (
            PracticeReport.SuggestedGoal.Target.tempo(song: "Basket Case", bpm: 90),
            Goal.Kind.tempo, 90, String?.some(PracticeItem.song(basketCase).key),
            "Basket Case: 5 clean in a row at 90 BPM"
        ),
        (
            .cleanStreak(song: "Basket Case", count: 10), .streak, 10,
            PracticeItem.song(basketCase).key, "Basket Case: 10 clean in a row"
        ),
        (.minutes(20), .time, 20, nil, "20 minutes of practice"),
    ])
    func aGoalWithANumberBecomesTodaysGoalOfItsKind(
        target: PracticeReport.SuggestedGoal.Target, kind: Goal.Kind, number: Int,
        item: String?, text: String
    ) throws {
        // Arrange
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday, target: target, cleanInARow: 5)

        // Act
        let (journal, goals) = try Self.accept(goal, songs: library)

        // Assert: the teacher's, of its kind, with its number and its song
        let accepted = try #require(goals.first)
        #expect(goals.count == 1)
        #expect(accepted.text == text)
        #expect(accepted.kind == kind && accepted.source == .teacher)
        #expect(try journal.targets(of: goals) == [accepted.id: number])
        #expect(try journal.items(of: goals)[accepted.id] == item)
    }

    @Test func aGoalForASongThisLibraryLacksComesInWords() throws {
        // Arrange
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday, target: .tempo(song: "Basket Case", bpm: 90), cleanInARow: 5)

        // Act: taken in where no song is called Basket Case
        let (journal, goals) = try Self.accept(goal, songs: [(SongID(), "Song B")])

        // Assert: its words, checked off by hand
        let accepted = try #require(goals.first)
        #expect(accepted.text == "Basket Case: 5 clean in a row at 90 BPM")
        #expect(accepted.kind == .text)
        #expect(try journal.targets(of: goals).isEmpty)
    }

    /// `goal`, suggested in a reply to Sam's week, taken in and accepted
    /// at `date`.
    private static func journal(
        accepting goal: PracticeReport.SuggestedGoal, at date: Date
    ) throws -> (Journal, Person) {
        let (journal, sam) = try journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: week).reply(
            by: "Ms. Lee")
        reply.suggestedGoals = [goal]
        try reply.takeIn(to: journal, songs: library)
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.accept(suggestion, for: sam, at: date)
        }
        return (journal, sam)
    }

    @Test func aTeachersGoalRunsFromTheDayTakenInUntilItsDate() throws {
        // Arrange: for next Monday, taken in on Tuesday afternoon
        let goal = PracticeReport.SuggestedGoal(day: Self.nextMonday, text: "Verse by heart")
        let tuesday = Self.monday + 86_400
        let calendar = Calendar.current

        // Act
        let (journal, sam) = try Self.journal(accepting: goal, at: tuesday + 3_600)

        // Assert: on Today each day from Tuesday to next Monday, and no other
        let days = (0...8).map { Self.monday + Double($0) * 86_400 }
        let shown = try days.map { try journal.goals(for: sam, on: $0).map(\.text) }
        #expect(shown == [[]] + Array(repeating: ["Verse by heart"], count: 7) + [[]])
        let accepted = try #require(try journal.goals(for: sam, on: tuesday).first)
        #expect(
            try journal.days(of: [accepted])[accepted.id]
                == .until(
                    from: calendar.startOfDay(for: tuesday),
                    by: calendar.startOfDay(for: Self.nextMonday)))
    }

    @Test func aTeachersGoalTakenInAfterItsDateIsForThatDayAlone() throws {
        // Arrange: for Monday, taken in on Wednesday
        let goal = PracticeReport.SuggestedGoal(day: Self.monday, text: "Verse by heart")
        let wednesday = Self.monday + 2 * 86_400

        // Act
        let (journal, sam) = try Self.journal(accepting: goal, at: wednesday)

        // Assert
        let accepted = try #require(try journal.goals(for: sam, on: wednesday).first)
        #expect(try journal.goals(for: sam, on: Self.monday).isEmpty)
        #expect(try journal.goals(for: sam, on: wednesday + 86_400).isEmpty)
        #expect(
            try journal.days(of: [accepted])[accepted.id]
                == .day(Calendar.current.startOfDay(for: wednesday)))
    }

    @Test func aGoalIsOnTheSongTheReportPracticedWhenTwoShareItsName() throws {
        // Arrange: a cover of Basket Case beside the song practiced
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday, target: .tempo(song: "Basket Case", bpm: 90), cleanInARow: 5)

        // Act
        let (journal, goals) = try Self.accept(
            goal, songs: [(basketCaseCover, "Basket Case")] + library)

        // Assert: on the song whose sessions the reviewer read
        #expect(try journal.items(of: goals).values.first == PracticeItem.song(basketCase).key)
    }

    @Test func aMarkIsOnTheSongTheReportPracticedWhenTwoShareItsName() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.marks = [.init(song: "Basket Case", status: "ableToPlay")]
        try reply.takeIn(to: journal, songs: [(basketCaseCover, "Basket Case")] + library)

        // Act
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.accept(suggestion, for: sam, at: Self.monday)
        }

        // Assert
        #expect(try journal.statuses(for: sam) == [basketCase: .ableToPlay])
    }

    @Test func aReportCarriesTheSectionsOfTheSongsItPracticed() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        let parts = [
            PracticeReport.Part(id: "verse-id", name: "Verse"),
            PracticeReport.Part(id: "chorus-id", name: "Chorus"),
        ]
        let package = FileManager.default.temporaryDirectory.appending(
            path: "Sections-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }

        // Act: shared, and opened
        try PracticeReport.make(
            from: journal, for: sam, in: Self.week, titles: [basketCase: "Basket Case"],
            sections: [basketCase: parts]
        ).write(to: package)
        let read = try PracticeReport.read(from: package)

        // Assert
        #expect(read.sections(of: "Basket Case") == parts)
        #expect(read.sections(of: "Song B").isEmpty)
    }

    @Test(arguments: [
        (
            PracticeReport.SuggestedGoal.Target.tempo(
                song: "Basket Case", bpm: 90, part: .init(id: "chorus-id", name: "Chorus")),
            "Basket Case, Chorus: 5 clean in a row at 90 BPM"
        ),
        (
            .cleanStreak(
                song: "Basket Case", count: 10, part: .init(id: "chorus-id", name: "Chorus")),
            "Basket Case, Chorus: 10 clean in a row"
        ),
    ])
    func aGoalOnASectionCountsThatSectionsReps(
        target: PracticeReport.SuggestedGoal.Target, text: String
    ) throws {
        // Arrange
        let goal = PracticeReport.SuggestedGoal(
            day: Self.nextMonday, target: target, cleanInARow: 5)

        // Act
        let (journal, goals) = try Self.accept(goal, songs: library)

        // Assert: said as Today says a part's, and only its reps count
        #expect(goals.map(\.text) == [text])
        #expect(try journal.items(of: goals).values.first == "section:chorus-id")
    }

    @Test(arguments: [
        (84, 92, "Whole song: best held 84 BPM, full speed 92 BPM"),
        (84, nil, "Whole song: best held 84 BPM"),
        (nil, 92, "Whole song: full speed 92 BPM"),
        (nil, nil, nil),
        (-5, 0, nil),
    ])
    func aTempoGoalSaysWhatItIsMeasuredAgainst(
        heldBPM: Int?, fullSpeedBPM: Int?, basis: String?
    ) throws {
        // Arrange: a week on Basket Case
        let (journal, sam) = try Self.journal()
        var report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, titles: [basketCase: "Basket Case"])
        report.sessions[0].heldBPM = heldBPM
        report.sessions[0].fullSpeedBPM = fullSpeedBPM

        // Act
        let said = report.tempoBasis(of: "Basket Case")

        // Assert
        #expect(said == basis)
    }

    @Test func aReplyFromBeforeSectionsReadsItsGoalOnTheWholeSong() throws {
        // Arrange: a tempo goal as a reply from before sections kept it
        let json = Data(#"{"tempo":{"song":"Basket Case","bpm":90}}"#.utf8)

        // Act
        let target = try JSONDecoder().decode(
            PracticeReport.SuggestedGoal.Target.self, from: json)

        // Assert
        #expect(target == .tempo(song: "Basket Case", bpm: 90))
        #expect(target.part == nil)
    }

    @Test func aReplyFromBeforeGoalKindsStillReadsItsGoalsInWords() throws {
        // Arrange: reply.json without its goal's target
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.suggestedGoals = [
            .init(day: Self.nextMonday, target: .minutes(20), cleanInARow: 5)
        ]
        let package = FileManager.default.temporaryDirectory.appending(
            path: "OldReply-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }
        try reply.write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["suggestedGoals"] = (json["suggestedGoals"] as? [[String: Any]])?.map { goal in
            var goal = goal
            goal["target"] = nil
            return goal
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert
        #expect(read.suggestedGoals.map(\.text) == ["20 minutes of practice"])
        #expect(read.suggestedGoals.first?.target == nil)
    }

    @Test(arguments: [
        (
            Goal.Kind.tempo, 90, String?.some("Basket Case"),
            PracticeReport.SuggestedGoal.Target?.some(.tempo(song: "Basket Case", bpm: 90))
        ),
        (.streak, 10, "Basket Case", .cleanStreak(song: "Basket Case", count: 10)),
        (.time, 20, nil, .minutes(20)),
        (.tempo, 90, nil, nil),
        (.time, 0, nil, nil),
        (.text, 20, "Basket Case", nil),
    ])
    func aTargetIsMadeOnceItHasAllItNeeds(
        kind: Goal.Kind, number: Int, song: String?,
        target: PracticeReport.SuggestedGoal.Target?
    ) {
        // Act
        let made = PracticeReport.SuggestedGoal.Target(kind: kind, number: number, song: song)

        // Assert
        #expect(made == target)
    }

    @Test func theSongsAGoalCanBeForAreThosePracticed() throws {
        // Arrange: Basket Case twice, Song B once, and a session of no song
        let (journal, sam) = try Self.journal()
        let songB = SongID()
        for (offset, song) in [basketCase, songB, nil].enumerated() {
            let start = Self.monday + Double(offset + 1) * 3_600
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, song: song, steps: [(.song, 10)], at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week,
            titles: [basketCase: "Basket Case", songB: "Song B"])

        // Assert: each once, A to Z
        #expect(report.songsPracticed == ["Basket Case", "Song B"])
    }
}

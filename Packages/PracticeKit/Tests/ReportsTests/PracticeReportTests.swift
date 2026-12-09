import Foundation
import Journal
import Reports
import Testing

@MainActor
struct PracticeReportTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// A journal with Sam's two sessions on Monday and Tuesday.
    private static func journal() throws -> (Journal, Person) {
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for day in 0..<2 {
            let start = monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: sam, plannedMinutes: 10, songPath: "Green Day/Basket Case",
                steps: [("song", 10)], at: start)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: nil, in: step, at: start + 60)
            try journal.recordRep(
                clean: false, coldRun: false, tempoBPM: nil, in: step, at: start + 90)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
            try journal.rate(
                session, feeling: .tooEasy, note: day == 0 ? "Chorus is clean" : "Rough day")
        }
        try journal.setStatus(.workingOn, of: "Green Day/Basket Case", for: sam, at: monday)
        return (journal, sam)
    }

    @Test func aReportCarriesTheWeekBySongNameWithPrivateNotesLeftOut() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "Report-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: folder) }
        let tuesday = Self.calendar.startOfDay(for: Self.monday + 86_400)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, privateDays: [tuesday], calendar: Self.calendar,
            at: Self.monday)
        try report.write(to: folder)
        let read = try PracticeReport.read(from: folder)

        // Assert
        #expect(read == report)
        #expect(read.sessions.count == 2)
        #expect(read.sessions.allSatisfy { $0.song == "Basket Case" })
        #expect(read.sessions.map(\.note) == ["Chorus is clean", ""])
        #expect(read.sessions.first?.steps.first.map { ($0.clean, $0.missed) } ?? (0, 0) == (1, 1))
        #expect(read.songs.map(\.song) == ["Basket Case"])
        #expect(
            FileManager.default.fileExists(
                atPath: folder.appending(path: "recordings").path(percentEncoded: false)))
    }

    @Test func aReplyComesBackAsCommentsAndSuggestionsToAccept() throws {
        // Arrange: a teacher replies with a comment, a goal and a mark
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        var reply = report.reply(by: "Ms. Lee")
        let session = try #require(report.sessions.first)
        reply.comments = [.init(id: UUID(), sessionID: session.id, day: nil, text: "Nice and even")]
        reply.suggestedGoals = [
            .init(id: UUID(), day: Self.monday + 7 * 86_400, text: "Verse at 90 BPM")
        ]
        reply.marks = [.init(id: UUID(), song: "Basket Case", status: "ableToPlay")]

        // Act: taken in twice
        let added = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])
        let again = try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])
        let pending = try journal.pendingSuggestions(for: sam)
        for suggestion in pending { try journal.accept(suggestion, for: sam, at: Self.monday) }

        // Assert
        #expect(added == 3 && again == 0)
        #expect(try journal.comments(for: sam).map(\.text) == ["Nice and even"])
        #expect(pending.count == 2)
        #expect(try journal.statuses(for: sam)["Green Day/Basket Case"] == .ableToPlay)
        let goals = try journal.goals(for: sam, on: Self.monday + 7 * 86_400)
        #expect(goals.map(\.text) == ["Verse at 90 BPM"])
        #expect(goals.first?.source == .teacher)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func aCommentOnADayComesBackOnThatDay() throws {
        // Arrange: a reviewer comments on Monday as a whole
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.comments = [
            .init(sessionID: nil, day: Self.monday, text: "At 0:42 in the take: lovely tone")
        ]

        // Act
        try reply.takeIn(to: journal, songPaths: [])

        // Assert: on the day, about no one session
        let comment = try #require(try journal.comments(for: sam).first)
        #expect(comment.day == Self.monday && comment.sessionID == nil)
        #expect(comment.text == "At 0:42 in the take: lovely tone")
    }

    @Test func aDeclinedSuggestionChangesNothing() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        var reply = try PracticeReport.make(from: journal, for: sam, in: Self.week).reply(
            by: "Ms. Lee")
        reply.marks = [.init(id: UUID(), song: "Basket Case", status: "fullyLearned")]
        try reply.takeIn(to: journal, songPaths: ["Green Day/Basket Case"])

        // Act
        for suggestion in try journal.pendingSuggestions(for: sam) {
            try journal.decline(suggestion)
        }

        // Assert
        #expect(try journal.statuses(for: sam)["Green Day/Basket Case"] == .workingOn)
        #expect(try journal.pendingSuggestions(for: sam).isEmpty)
    }

    @Test func aReportIsNotAReplyAndStrangersAreRefused() throws {
        // Arrange
        let (journal, sam) = try Self.journal()
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        let other = try Journal(url: nil)

        // Act & Assert
        #expect(throws: PracticeReport.ReplyFailure.notAReply) {
            try report.takeIn(to: journal, songPaths: [])
        }
        #expect(throws: PracticeReport.ReplyFailure.unknownPerson) {
            try report.reply(by: "Ms. Lee").takeIn(to: other, songPaths: [])
        }
    }

    @Test func aReportCarriesTheTakesItIsGivenAsRecordings() throws {
        // Arrange: a take's file, and a report that lists it
        let (journal, sam) = try Self.journal()
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "ReportTakes-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let take = folder.appending(path: "take.flac")
        try Data("a take".utf8).write(to: take)
        var report = try PracticeReport.make(from: journal, for: sam, in: Self.week)
        let recording = PracticeReport.Recording(
            song: "Song A", recordedAt: Self.week.start + 3_600, speed: 0.75)
        report.recordings = [recording]

        // Act
        let package = folder.appending(path: "Sam.practicekit")
        try report.write(to: package, recordings: [recording.id: take])
        let read = try PracticeReport.read(from: package)

        // Assert: listed, and its file inside the package under its own name
        #expect(read.recordings == [recording])
        #expect(
            try Data(contentsOf: PracticeReport.file(of: recording, in: package))
                == Data("a take".utf8))
    }

    @Test func aReportSaysHowEachSessionEndedAndWhatItsStepsWere() throws {
        // Arrange: a scale session stopped early
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 5, songPath: nil,
            steps: [.init(kind: "scale", minutes: 5, title: "F major, position 3")],
            at: Self.monday)
        try journal.end(
            session, as: .stopped, at: Self.monday + 120, pausedSeconds: 0, stepSeconds: [nil])

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert
        #expect(report.sessions.first?.ending == "stopped")
        #expect(report.sessions.first?.steps.first?.title == "F major, position 3")
    }

    @Test func aSessionNamesEachStepThatWorkedOnSomethingOrCameToSomething() throws {
        // Arrange: a scale with nothing counted, a rest, and a song with reps
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 15, songPath: "Song A",
            steps: [
                .init(kind: "scale", minutes: 5, title: "F major, position 3"),
                .init(kind: "rest", minutes: 5, title: nil),
                .init(kind: "song", minutes: 5, title: nil),
            ],
            at: Self.monday)
        let song = session.orderedSteps[2]
        try journal.recordRep(
            clean: true, coldRun: false, tempoBPM: nil, in: song, at: Self.monday + 700)
        try journal.finish(session, at: Self.monday + 900, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert: the scale by its title, the song by its reps, no rest
        let named = try #require(report.sessions.first).namedSteps
        #expect(named.map(\.kind) == ["scale", "song"])
    }

    @Test func aReportSaysTheTempoOfEachStepsCleanRepsAndItsChordChanges() throws {
        // Arrange: clean reps at 80 and 88, and a minute of changes
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A", steps: [("chordChanges", 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        for (offset, tempo) in [80, 88].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: tempo, in: step,
                at: Self.monday + Double(offset + 1) * 30)
        }
        try journal.recordChanges(21, of: "G→C", in: "Song A", for: sam, at: Self.monday + 200)
        try journal.leave(step, at: Self.monday + 300)
        try journal.finish(session, at: Self.monday + 300, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert
        let reported = try #require(report.sessions.first?.steps.first)
        #expect(reported.tally.line == "2 clean at 80–88 BPM, 0 missed; G→C: 21 in a minute")
    }

    @Test func aReportSaysWhatLoopAStepsRunsWereOver() throws {
        // Arrange: a song step, a run of the whole song at 70, then two
        // over a loop at 76, a minute apart
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, plannedMinutes: 10, songPath: "Song A", steps: [("song", 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        let loop = RepLoop(seconds: 62...68, leeway: 2)
        for (offset, over) in [nil, loop, loop].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: over == nil ? 70 : 76,
                covering: over == nil ? .wholeSong : .loop, over: over, in: step,
                at: Self.monday + Double(offset + 1) * 60)
        }
        try journal.finish(session, at: Self.monday + 300, pausedSeconds: 0)
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "Report-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: folder) }

        // Act: shared, and opened
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: folder)
        let opened = try PracticeReport.read(from: folder)

        // Assert: the teacher reads the song's run apart from the loop's,
        // and the loop's faster tempo isn't the song's best
        let reported = try #require(opened.sessions.first?.steps.first)
        #expect(
            reported.line
                == "Clean at 70 BPM · loop 1:02–1:08: 2 clean at 76 BPM, 0 missed, 2 min")
        #expect(opened.tempoTrends().first?.bests == [70])
    }

    @Test func aReportFromBeforeEndingsAndTitlesStillOpens() throws {
        // Arrange: report.json without a session's ending or a step's title
        let (journal, sam) = try Self.journal()
        let package = FileManager.default.temporaryDirectory.appending(
            path: "OldReport-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        let sessions = try #require(json["sessions"] as? [[String: Any]])
        json["sessions"] = sessions.map { session in
            var session = session
            session["ending"] = nil
            session["steps"] = (session["steps"] as? [[String: Any]])?.map { step in
                var step = step
                step["title"] = nil
                step["reps"] = nil
                return step
            }
            return session
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert: the steps' lines say what those reports kept
        #expect(read.sessions.count == 2)
        #expect(read.sessions.allSatisfy { $0.ending == nil })
        #expect(read.sessions.first?.steps.first?.line == "1 clean, 1 missed")
    }

    @Test func aReportFromBeforeRecordingsStillOpens() throws {
        // Arrange: report.json without the recordings field
        let (journal, sam) = try Self.journal()
        let package = FileManager.default.temporaryDirectory.appending(
            path: "OldReport-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }
        try PracticeReport.make(from: journal, for: sam, in: Self.week).write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["recordings"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert
        #expect(read.recordings.isEmpty)
    }
}

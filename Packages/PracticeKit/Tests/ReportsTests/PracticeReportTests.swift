import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// The song "Basket Case" names in these tests.
private let basketCase = SongID()
/// The song "Song A" names in these tests.
private let songA = SongID()

@MainActor
struct PracticeReportTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)
    /// F major in position 3, by its id in the scale path.
    private static let fMajor = "5-major-3"

    /// A journal with Sam's two sessions on Monday and Tuesday, each
    /// begun where `calendar` names its day.
    private static func journal(calendar: Calendar = .current) throws -> (Journal, Person) {
        let journal = try Journal.inMemory(knowing: [basketCase: "Basket Case", songA: "Song A"])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for day in 0..<2 {
            let start = monday + Double(day) * 86_400
            let session = try journal.startSession(
                for: sam, song: basketCase,
                steps: [(.song, 10)], at: start, calendar: calendar)
            let step = try #require(session.orderedSteps.first)
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .unmeasured, in: step, at: start + 60)
            try journal.recordRep(
                clean: false, coldRun: false, tempo: .unmeasured, in: step, at: start + 90)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
            try journal.rate(
                session, feeling: .tooEasy, note: day == 0 ? "Chorus is clean" : "Rough day")
        }
        try journal.setStatus(.workingOn, of: basketCase, for: sam, at: monday)
        return (journal, sam)
    }

    @Test func aReportCarriesTheWeekBySongNameWithPrivateNotesLeftOut() throws {
        // Arrange
        let (journal, sam) = try Self.journal(calendar: Self.calendar)
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "Report-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: folder) }
        let tuesday = Self.calendar.startOfDay(for: Self.monday + 86_400)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: Self.week, privateDays: [tuesday],
            calendar: Self.calendar, at: Self.monday)
        try report.write(to: folder)
        let read = try PracticeReport.read(from: folder)

        // Assert
        #expect(read == report)
        #expect(read.sessions.count == 2)
        let song = PracticeReport.Song(id: basketCase, name: "Basket Case", lengthSeconds: 180)
        #expect(read.sessions.allSatisfy { $0.song == song })
        #expect(read.sessions.map(\.note) == ["Chorus is clean", ""])
        #expect(read.sessions.first?.steps.first.map { ($0.clean, $0.missed) } ?? (0, 0) == (1, 1))
        #expect(read.songs.map(\.song) == [song])
        #expect(
            FileManager.default.fileExists(
                atPath: folder.appending(path: "recordings").path(percentEncoded: false)))
    }

    @Test func aReportsLastDayIsTheDayItsDaysEndOn() throws {
        // Arrange: Monday and Tuesday chosen, ending as Wednesday begins
        let (journal, sam) = try Self.journal()
        let start = Self.calendar.startOfDay(for: Self.monday)
        let days = DateInterval(start: start, end: start + 2 * 86_400)

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: days)

        // Assert: Tuesday, not the Wednesday its end is the start of
        #expect(Self.calendar.isDate(report.lastDay, inSameDayAs: Self.monday + 86_400))
    }

    @Test func aReportOfNoTimeEndsOnTheDayItStarts() throws {
        // Arrange
        let (journal, sam) = try Self.journal()

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: Self.monday, duration: 0))

        // Assert
        #expect(report.lastDay == Self.monday)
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
            song: .init(id: songA, name: "Song A"), recordedAt: Self.week.start + 3_600,
            speed: 0.75)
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
        let journal = try Journal.inMemory(knowing: basketCase, songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: nil,
            steps: [.init(step: .scale, minutes: 5, item: .scale(id: Self.fMajor))],
            at: Self.monday)
        try journal.end(
            session, as: .stopped, at: Self.monday + 120,
            measured: .init(pausedSeconds: 0, tuningSeconds: 0, stepSeconds: [nil]))

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert
        #expect(report.sessions.first?.ending == .stopped)
        #expect(report.sessions.first?.steps.first?.title == "F major, position 3")
    }

    @Test func aSessionNamesEachStepThatWorkedOnSomethingOrCameToSomething() throws {
        // Arrange: a scale with nothing counted, a rest, and a song with reps
        let journal = try Journal.inMemory(knowing: basketCase, songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [
                .init(step: .scale, minutes: 5, item: .scale(id: Self.fMajor)),
                .init(step: .rest, minutes: 5),
                .init(step: .song, minutes: 5),
            ],
            at: Self.monday)
        let song = session.orderedSteps[2]
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .unmeasured, in: song, at: Self.monday + 700)
        try journal.finish(session, at: Self.monday + 900, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert: the scale by its title, the song by its reps, no rest
        let named = try #require(report.sessions.first).namedSteps
        #expect(named.map(\.kind) == ["scale", "song"])
    }

    @Test func aReportSaysTheTempoOfEachStepsCleanRepsAndItsChordChanges() throws {
        // Arrange: clean reps at 80 and 88, and a minute of changes
        let journal = try Journal.inMemory(knowing: basketCase, songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.chordChanges, 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        try journal.enter(step, at: Self.monday)
        for (offset, tempo) in [80, 88].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .metronome(bpm: tempo), in: step,
                at: Self.monday + Double(offset + 1) * 30)
        }
        try journal.recordChanges(21, of: "G→C", in: songA, for: sam, at: Self.monday + 200)
        try journal.leave(step, at: Self.monday + 300)
        try journal.finish(session, at: Self.monday + 300, pausedSeconds: 0)

        // Act
        let report = try PracticeReport.make(from: journal, for: sam, in: Self.week)

        // Assert
        let reported = try #require(report.sessions.first?.steps.first)
        #expect(reported.tally.line == "2 clean at 80–88 BPM, 0 misses; G→C: 21 in a minute")
    }

    @Test func aReportSaysWhatLoopAStepsRunsWereOver() throws {
        // Arrange: a song step, a run of the whole song at 70, then two
        // over a loop at 76, a minute apart
        let journal = try Journal.inMemory(knowing: basketCase, songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA, steps: [(.song, 10)],
            at: Self.monday)
        let step = try #require(session.orderedSteps.first)
        let loop = RepLoop(seconds: 62...68, leeway: 2)
        for (offset, over) in [nil, loop, loop].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: over == nil ? 70 : 76),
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
        // and the loop's runs hold no tempo of the song
        let reported = try #require(opened.sessions.first?.steps.first)
        #expect(
            reported.line(cleanInARow: 5)
                == "Clean at 70 BPM · loop 1:02–1:08: 2 clean at 76 BPM, 0 misses, 2 min")
        #expect(opened.tempoTrends().isEmpty)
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
        #expect(read.sessions.first?.steps.first?.line(cleanInARow: 5) == "1 clean, 1 miss")
    }

    @Test func aReportFromBeforeItsTimeZoneWasKeptReadsInTheReaders() throws {
        // Arrange: report.json without the person's time zone
        let (journal, sam) = try Self.journal()
        let package = FileManager.default.temporaryDirectory.appending(
            path: "OldReport-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }
        try PracticeReport.make(from: journal, for: sam, in: Self.week, calendar: Self.calendar)
            .write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["timeZone"] = nil
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert
        #expect(read.timeZone == nil)
        #expect(read.calendar.timeZone == Calendar.current.timeZone)
    }

    /// A report comes from another Mac, so its numbers can be anything:
    /// none may stop the review.
    @Test func aReportWithImpossibleNumbersStillReads() throws {
        // Arrange: report.json with numbers no PracticeKit would write
        let (journal, sam) = try Self.journal()
        let package = FileManager.default.temporaryDirectory.appending(
            path: "OddReport-\(UUID().uuidString).practicekit")
        defer { try? FileManager.default.removeItem(at: package) }
        try PracticeReport.make(from: journal, for: sam, in: Self.week, calendar: Self.calendar)
            .write(to: package)
        let file = package.appending(path: "report.json")
        var json = try #require(
            try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["cleanInARow"] = -1
        let sessions = try #require(json["sessions"] as? [[String: Any]])
        json["sessions"] = sessions.map { session in
            var session = session
            session["plannedMinutes"] = Int.max
            session["practicedMinutes"] = Int.max
            session["practicedSeconds"] = 1e300
            session["heldBPM"] = -5
            session["fullSpeedBPM"] = 0
            return session
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)

        // Act
        let read = try PracticeReport.read(from: package)

        // Assert: what it says can't be read as a number to count by
        #expect(read.cleanInARow == 5)
        #expect(read.summary().first == "Practiced on 2 days: 2880 of 2880 minutes")
        #expect(read.tempoTrends().isEmpty)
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

/// The day a person's practice history began, which a report carries
/// and says where the days it covers start before it: a person added
/// after a new practice history began has no practice before.
@MainActor
struct ReportHistoryStartTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// "Dec 28, 2026", as a report names the day a history began.
    private static func said(_ day: Date) -> String {
        day.formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, timeZone: calendar.timeZone))
    }

    @Test func aReportFromBeforeThePersonsHistoryBeganSaysWhenItDid() throws {
        // Arrange: Sam, added today, and the days from three before
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let began = Self.calendar.startOfDay(for: sam.createdAt)
        let days = DateInterval(start: began - 3 * 86_400, duration: 4 * 86_400)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: days, calendar: Self.calendar)

        // Assert: carried, in the reply too, and said
        #expect(report.historyBeganOn == began)
        #expect(report.reply(by: "Ms. Lee").historyBeganOn == began)
        #expect(
            report.historyStartSaid
                == "Sam's practice history began on \(Self.said(began)), so the days before it "
                + "show no practice.")
    }

    @Test func aReportFromTheDayThePersonsHistoryBeganSaysNothingOfIt() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let began = Self.calendar.startOfDay(for: sam.createdAt)

        // Act
        let report = try PracticeReport.make(
            from: journal, for: sam, in: DateInterval(start: began, duration: 86_400),
            calendar: Self.calendar)

        // Assert
        #expect(report.historyBeganOn == began)
        #expect(report.historyStartSaid == nil)
    }
}

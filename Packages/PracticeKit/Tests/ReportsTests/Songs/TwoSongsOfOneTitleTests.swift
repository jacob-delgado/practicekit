import Foundation
import Journal
import PracticeVocabulary
import Reports
import Testing

/// Basket Case, as recorded.
private let basketCase = SongID()
/// The person's own cover of it, under the same title.
private let cover = SongID()

/// Harbor Road, whose title no other song shares.
private let harborRoad = SongID()

/// Two songs of one title, told apart by their identities wherever a
/// report or its reply names them: what a goal can be on, the takes heard
/// under a session, and a progress mark; and by their artists wherever
/// the reviewer reads them, and in the goal sent back.
@MainActor
struct TwoSongsOfOneTitleTests {
    private static let monday = Date(timeIntervalSince1970: 1_796_040_000)
    private static let week = DateInterval(start: monday - 86_400, duration: 8 * 86_400)

    /// Sam's week: Basket Case at 10:00 held at 84 BPM of 92, and the
    /// cover at 11:00 held at 70 of 80, ten minutes each.
    private static func report() throws -> PracticeReport {
        let journal = try Journal.inMemory(
            knowing: [basketCase: "Basket Case", cover: "Basket Case"])
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, song) in [basketCase, cover].enumerated() {
            let start = monday + Double(offset) * 3_600
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 10)], at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var report = try PracticeReport.make(from: journal, for: sam, in: week)
        report.sessions[0].heldBPM = 84
        report.sessions[0].fullSpeedBPM = 92
        report.sessions[1].heldBPM = 70
        report.sessions[1].fullSpeedBPM = 80
        return report
    }

    @Test func eachIsASongAGoalCanBeForMeasuredByItsOwnSessions() throws {
        // Arrange
        let report = try Self.report()

        // Act
        let practiced = report.songsPracticed

        // Assert
        #expect(Set(practiced.map(\.id)) == [basketCase, cover])
        #expect(practiced.map(\.name) == ["Basket Case", "Basket Case"])
        #expect(
            report.tempoBasis(of: basketCase) == "Whole song: best held 84 BPM, full speed 92 BPM")
        #expect(report.tempoBasis(of: cover) == "Whole song: best held 70 BPM, full speed 80 BPM")
    }

    @Test func aTakeIsHeardUnderTheSessionOfItsOwnSong() throws {
        // Arrange: a take of the cover recorded while Basket Case's
        // session ran
        var report = try Self.report()
        let take = PracticeReport.Recording(
            song: .init(id: cover, name: "Basket Case"), recordedAt: Self.monday + 300,
            speed: 1)
        report.recordings = [take]

        // Act
        let underBasketCase = report.recordings(of: report.sessions[0])

        // Assert: on its own, as no session of the cover ran then
        #expect(underBasketCase.isEmpty)
        #expect(report.recordingsOutsideSessions() == [take])
    }

    /// Sam's week of Basket Case by Green Day, at 10:00, the cover by Sam,
    /// at 11:00, and Harbor Road by The Tides, at 12:00, ten minutes each.
    private static func reportWithArtists() throws -> PracticeReport {
        let journal = try Journal(storage: .inMemory)
        try journal.know(basketCase, titled: "Basket Case", by: "Green Day")
        try journal.know(cover, titled: "Basket Case", by: "Sam")
        try journal.know(harborRoad, titled: "Harbor Road", by: "The Tides")
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, song) in [basketCase, cover, harborRoad].enumerated() {
            let start = monday + Double(offset) * 3_600
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 10)], at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        return try PracticeReport.make(from: journal, for: sam, in: week)
    }

    @Test func eachIsNamedWithItsArtistWhereAnotherSharesItsTitle() throws {
        // Arrange
        let report = try Self.reportWithArtists()

        // Act
        let named = Dictionary(
            uniqueKeysWithValues: report.songsPracticed.map { ($0.id, report.name(of: $0)) })

        // Assert
        #expect(
            named == [
                basketCase: "Basket Case by Green Day", cover: "Basket Case by Sam",
                harborRoad: "Harbor Road",
            ])
        #expect(report.songsPracticed.first { $0.id == harborRoad }?.artist == "The Tides")
    }

    @Test func aGoalOnOneSaysWhoseItIs() throws {
        // Arrange
        let report = try Self.reportWithArtists()
        let song = try #require(report.songsPracticed.first { $0.id == cover })

        // Act
        let goal = PracticeReport.SuggestedGoal(
            day: Self.monday + 7 * 86_400, target: .tempo(song: song, bpm: 90), cleanInARow: 5,
            naming: report.name(of:))

        // Assert
        #expect(goal.text == "Basket Case by Sam: 5 clean in a row at 90 BPM")
    }

    @Test func aMarkOnOneLeavesTheOtherAsTheReportHasIt() throws {
        // Arrange
        let report = try Self.report()
        let statuses = report.sessions.compactMap(\.song).map {
            PracticeReport.SongStatus(song: $0, status: "workingOn")
        }
        var draft = ReplyDraft()

        // Act
        draft.mark(.init(id: cover, name: "Basket Case"), as: "ableToPlay")

        // Assert
        #expect(statuses.map { draft.status(of: $0) } == ["workingOn", "ableToPlay"])
    }

    @Test func marksOnBothKeptWithTheReplyReadBackApart() throws {
        // Arrange
        let report = try Self.report()
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "TwoSongsOfOneTitle-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let drafts = ReplyDrafts(folder: folder, reviewer: "Ms. Lee")
        let songs = report.sessions.compactMap(\.song)
        var draft = ReplyDraft()
        draft.mark(songs[0], as: "fullyLearned")
        draft.mark(songs[1], as: "ableToPlay")

        // Act
        try drafts.keep(draft, for: report)
        let read = try drafts.draft(for: report)

        // Assert
        #expect(
            songs.map { read.status(of: .init(song: $0, status: "workingOn")) } == [
                "fullyLearned", "ableToPlay",
            ])
    }
}

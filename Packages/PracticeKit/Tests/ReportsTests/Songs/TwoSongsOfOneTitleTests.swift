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
        try reportWithArtists(in: Journal(storage: .inMemory))
    }

    /// The week ``reportWithArtists()`` reads, kept in `journal`.
    private static func reportWithArtists(in journal: Journal) throws -> PracticeReport {
        try journal.know(basketCase, titled: "Basket Case", by: "Green Day")
        try journal.know(cover, titled: "Basket Case", by: "Sam")
        try journal.know(harborRoad, titled: "Harbor Road", by: "The Tides")
        return try week(of: [basketCase, cover, harborRoad], in: journal)
    }

    /// Sam's week of `songs`, known to `journal`, an hour apart from
    /// 10:00, ten minutes each, each held at 80 BPM of 100.
    private static func week(of songs: [SongID], in journal: Journal) throws -> PracticeReport {
        let sam = try journal.addPerson(named: "Sam", role: .student)
        for (offset, song) in songs.enumerated() {
            let start = monday + Double(offset) * 3_600
            let session = try journal.startSession(
                for: sam, song: song, steps: [(.song, 10)], at: start)
            try journal.finish(session, at: start + 600, pausedSeconds: 0)
        }
        var report = try PracticeReport.make(from: journal, for: sam, in: week)
        for index in report.sessions.indices {
            report.sessions[index].heldBPM = 80
            report.sessions[index].fullSpeedBPM = 100
        }
        return report
    }

    /// What the review calls each song the report practiced, by its
    /// identity.
    private static func names(in report: PracticeReport) -> [SongID: String] {
        Dictionary(
            uniqueKeysWithValues: report.songsPracticed.map { ($0.id, report.name(of: $0)) })
    }

    /// A take shared with the report names its song as the report does:
    /// built as the app builds it, from the journal's songs, and named
    /// by its identity among the songs the report names.
    @Test func aTakeOfOneIsNamedWithItsArtist() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        var report = try Self.reportWithArtists(in: journal)
        let songs = try PracticeReport.SongLookup(journal)

        // Act
        report.recordings = [
            PracticeReport.Recording(song: songs[cover], recordedAt: Self.monday, speed: 1)
        ]

        // Assert
        #expect(
            songs[cover]
                == PracticeReport.Song(
                    id: cover, name: "Basket Case", artist: "Sam", lengthSeconds: 180))
        #expect(report.recordings.map { report.name(of: $0.song) } == ["Basket Case by Sam"])
        #expect(report.name(of: .init(id: cover, name: "Basket Case")) == "Basket Case by Sam")
    }

    @Test func eachSessionsHeadingNamesItsSongApart() throws {
        // Arrange
        let report = try Self.reportWithArtists()

        // Act
        let headings = report.sessions.map(report.heading(of:))

        // Assert
        #expect(headings[0].contains(", Basket Case by Green Day (full speed 100 BPM)"))
        #expect(headings[1].contains(", Basket Case by Sam (full speed 100 BPM)"))
        #expect(headings[2].contains(", Harbor Road (full speed 100 BPM)"))
    }

    @Test func eachTempoLineNamesItsSongApart() throws {
        // Arrange
        let report = try Self.reportWithArtists()

        // Act
        let lines = report.tempoTrends().map(\.line)

        // Assert
        #expect(lines.count == 3)
        #expect(lines[0].hasPrefix("Basket Case by Green Day (full speed 100 BPM): 80 BPM on "))
        #expect(lines[1].hasPrefix("Basket Case by Sam (full speed 100 BPM): 80 BPM on "))
        #expect(lines[2].hasPrefix("Harbor Road (full speed 100 BPM): 80 BPM on "))
    }

    /// One artist's two recordings of a title, the second written in
    /// capitals, as tags can be: the same title, told apart by length.
    @Test func oneArtistsTwoOfATitleAreToldApartByLength() throws {
        // Arrange
        let (studio, live) = (SongID(), SongID())
        let journal = try Journal(storage: .inMemory)
        try journal.know(studio, titled: "Wonderwall", by: "Oasis", lasting: 258)
        try journal.know(live, titled: "WONDERWALL", by: "oasis", lasting: 302.4)

        // Act
        let report = try Self.week(of: [studio, live], in: journal)

        // Assert
        #expect(
            Self.names(in: report) == [
                studio: "Wonderwall by Oasis (4:18)", live: "WONDERWALL by oasis (5:02)",
            ])
    }

    /// A song whose tags name no one is told from its namesake by its
    /// length, the other by its artist.
    @Test func oneByNoOneIsToldApartByLength() throws {
        // Arrange
        let journal = try Journal(storage: .inMemory)
        try journal.know(basketCase, titled: "Basket Case", by: "Green Day")
        try journal.know(cover, titled: "Basket Case", lasting: 190)

        // Act
        let report = try Self.week(of: [basketCase, cover], in: journal)

        // Assert
        #expect(
            Self.names(in: report) == [
                basketCase: "Basket Case by Green Day", cover: "Basket Case (3:10)",
            ])
    }

    /// Songs of one title are listed by artist, one by no one first,
    /// then by identity, so the list reads the same each time.
    @Test func songsOfOneTitleAreListedByArtist() throws {
        // Arrange
        let original = SongID()
        let journal = try Journal(storage: .inMemory)
        try journal.know(cover, titled: "Basket Case", by: "Sam")
        try journal.know(original, titled: "Basket Case", by: "Green Day")
        try journal.know(basketCase, titled: "basket case")

        // Act
        let report = try Self.week(of: [cover, original, basketCase], in: journal)

        // Assert
        #expect(report.songsPracticed.map(\.id) == [basketCase, original, cover])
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

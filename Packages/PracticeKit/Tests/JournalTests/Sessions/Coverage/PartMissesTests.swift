import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// The song "Song B" names in these tests.
private let songB = SongID()

/// A song's misses today in each of its parts, which a long day's middle
/// step works on the most of.
@MainActor
struct PartMissesTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    /// Song A's verse and chorus, as the journal keeps them.
    private static let sections = [
        SongSection(name: "Verse", start: 10, end: 30),
        SongSection(name: "Chorus", start: 30, end: 50),
    ]
    private static let verseID = sections[0].id
    private static let chorusID = sections[1].id
    private static let chorus = RepCoverage.section(id: chorusID, name: "Chorus")
    private static let verse = RepCoverage.section(id: verseID, name: "Verse")
    /// Song A's parts: the verse, then the chorus; five clean in a row
    /// fix one.
    private static let songAParts = PartsOfSong(
        song: songA,
        sections: [
            .init(id: verseID, seconds: 10...30), .init(id: chorusID, seconds: 30...50),
        ],
        cleanToPass: 5)

    /// A journal that knows Song A, with its verse and chorus, and Song B.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA, songB)
        try journal.setSections(SongSections(sections), of: songA)
        return journal
    }

    /// `person`'s session on `song` at `date`, one song step with reps
    /// clean or missed over what each covered; finished unless `finished`
    /// says not.
    @discardableResult
    private static func session(
        on song: SongID = songA, at date: Date = noon,
        _ reps: [(clean: Bool, covering: RepCoverage)], over loop: RepLoop? = nil,
        finished: Bool = true,
        by person: Person, in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: song,
            steps: [.init(step: .song, minutes: 10)], at: date)
        let step = try #require(session.orderedSteps.first)
        for (offset, rep) in reps.enumerated() {
            try journal.recordRep(
                clean: rep.clean, coldRun: false, tempo: .song(atBPM: 80), covering: rep.covering,
                over: loop, in: step, at: date + Double(offset + 1))
        }
        if finished { try journal.finish(session, at: date + 600, pausedSeconds: 0) }
        return session
    }

    @Test func eachPartsMissesTodayAreCounted() throws {
        // Arrange: two misses over the chorus and one over the verse, in
        // two sessions; a clean run and a miss over the whole song
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, Self.chorus), (true, Self.chorus), (false, .wholeSong)], by: sam,
            in: journal)
        try Self.session(
            at: Self.noon + 3_600, [(false, Self.chorus), (false, Self.verse)], by: sam,
            in: journal)

        // Act
        let misses = try journal.missesByPart(
            Self.songAParts, for: sam, onDayOf: Self.noon + 7_200)

        // Assert
        #expect(misses == [Self.chorusID: 2, Self.verseID: 1])
    }

    @Test func aPartPlayedCleanUntilItPassedHasNoMissesLeft() throws {
        // Arrange: two misses over the verse, then five clean over it
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, Self.verse), (false, Self.verse)]
                + Array(repeating: (true, Self.verse), count: 5),
            by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses.isEmpty)
    }

    @Test func aPassNeedsItsCleanRunsInARow() throws {
        // Arrange: three misses over the verse, three clean, the chorus
        // played, then two clean over the verse: five clean, not in a row
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            Array(repeating: (false, Self.verse), count: 3)
                + Array(repeating: (true, Self.verse), count: 3)
                + Array(repeating: (true, Self.chorus), count: 4)
                + Array(repeating: (true, Self.verse), count: 2),
            by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.verseID: 3])
    }

    @Test func fiveCleanInARowOverTheWholeSongPassEveryPart() throws {
        // Arrange: misses over both parts, then five clean over the whole
        // song
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, Self.verse), (false, Self.chorus)]
                + Array(repeating: (true, .wholeSong), count: 5),
            by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses.isEmpty)
    }

    @Test func cleanRunsOnALoopInsideAPartDontPassIt() throws {
        // Arrange: a miss on two bars inside the verse, then five clean on
        // them: the verse as a whole still has to pass
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)] + Array(repeating: (true, .loop), count: 5),
            over: RepLoop(seconds: 14...18, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.verseID: 1])
    }

    @Test func aLoopWhereTwoPartsOverlapCountsInTheLater() throws {
        // Arrange: the chorus saved with a bar before it, over the verse's
        // end, and a miss on a loop whose middle is in both
        let song = PartsOfSong(
            song: songA,
            sections: [
                .init(id: Self.verseID, seconds: 10...30),
                .init(id: Self.chorusID, seconds: 28...50),
            ],
            cleanToPass: 5)
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 26...32, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(song, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.chorusID: 1])
    }

    @Test func aLoopInAPartSharingAnotherPartsStartCountsInIt() throws {
        // Arrange: a hard bar marked at the chorus's start, the two
        // starting together, and a miss on a loop inside it
        let hardBar = SectionID()
        let song = PartsOfSong(
            song: songA,
            sections: [
                .init(id: Self.verseID, seconds: 10...30), .init(id: hardBar, seconds: 30...34),
                .init(id: Self.chorusID, seconds: 30...50),
            ],
            cleanToPass: 5)
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 31...33, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(song, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [hardBar: 1])
    }

    @Test func aLoopInASpotAcrossWhereTwoMeetCountsInTheSpot() throws {
        // Arrange: the way into the chorus marked across where the verse
        // meets it, and a miss on a loop over the change
        let wayIn = SectionID()
        let song = PartsOfSong(
            song: songA,
            sections: [
                .init(id: Self.verseID, seconds: 10...30), .init(id: wayIn, seconds: 28...32),
                .init(id: Self.chorusID, seconds: 30...50),
            ],
            cleanToPass: 5)
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 29...31, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(song, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [wayIn: 1])
    }

    @Test func aLoopReachingPastAPartInsideAnotherCountsInTheOneHoldingIt() throws {
        // Arrange: a hard bar marked inside the chorus, and a miss on a
        // loop from a moment before it to a moment after: the loop lies
        // in the chorus, not in the hard bar
        let hardBar = SectionID()
        let song = PartsOfSong(
            song: songA,
            sections: [
                .init(id: Self.verseID, seconds: 10...30),
                .init(id: Self.chorusID, seconds: 30...50),
                .init(id: hardBar, seconds: 40...44),
            ],
            cleanToPass: 5)
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 39...45, leeway: 0.5), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(song, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.chorusID: 1])
    }

    @Test func aLoopOutsideEveryPartCountsInNone() throws {
        // Arrange: a miss on a loop past the song's last part
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 60...64, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses.isEmpty)
    }

    @Test func aMissOnALoopInsideAPartIsAMissThere() throws {
        // Arrange: a miss on two bars inside the verse, looped on their own
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 14...18, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.verseID: 1])
    }

    @Test func anotherSongsOrAnotherDaysMissesArentCounted() throws {
        // Arrange
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(on: songB, [(false, Self.chorus)], by: sam, in: journal)
        try Self.session(at: Self.noon - 86_400, [(false, Self.chorus)], by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.songAParts, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses.isEmpty)
    }

    @Test func theSessionUnderWayCounts() throws {
        // Arrange: today's first stretch, not yet finished
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let underWay = try Self.session(
            [(false, Self.verse), (false, Self.verse)], finished: false, by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(
            Self.songAParts, for: sam, onDayOf: Self.noon + 60, alsoIn: underWay)

        // Assert
        #expect(misses == [Self.verseID: 2])
    }

    @Test func aRunThroughThatSlippedInAPartIsAMissThere() throws {
        // Arrange: a review of Song A that slipped in the verse
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.review(slippingAt: Self.noon + 60, by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(
            Self.songAParts, for: sam, onDayOf: Self.noon, calendar: Self.utc)

        // Assert
        #expect(misses == [Self.verseID: 1])
    }

    @Test func aSlipBeforeMidnightInTheSessionUnderWayCounts() throws {
        // Arrange: a session begun at ten to midnight, its review slipping
        // in the verse at five to, still under way at twenty past
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let underWay = try Self.review(
            at: Self.midnight - 600, slippingAt: Self.midnight - 300, finished: false, by: sam,
            in: journal)

        // Act
        let misses = try journal.missesByPart(
            Self.songAParts, for: sam, onDayOf: Self.midnight + 1_200, alsoIn: underWay,
            calendar: Self.utc)

        // Assert
        #expect(misses == [Self.verseID: 1])
    }

    @Test func aSlipPastMidnightInYesterdaysSessionDoesNotCount() throws {
        // Arrange: a session begun at ten to midnight, its review slipping
        // in the verse at ten past, finished
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.review(
            at: Self.midnight - 600, slippingAt: Self.midnight + 600, by: sam, in: journal)

        // Act: that evening
        let misses = try journal.missesByPart(
            Self.songAParts, for: sam, onDayOf: Self.midnight + 72_000, calendar: Self.utc)

        // Assert
        #expect(misses.isEmpty)
    }

    /// Midnight after ``noon``'s day, in UTC.
    private static let midnight = noon + 43_200

    private static var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// `person`'s session on Song B begun at `start` in UTC, its review of
    /// Song A run through at `slip` and stopped, slipping in the verse;
    /// finished unless `finished` says not.
    @discardableResult
    private static func review(
        at start: Date = noon, slippingAt slip: Date, finished: Bool = true, by person: Person,
        in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: songB,
            steps: [.init(step: .review, minutes: 10, item: .song(songA))], at: start,
            calendar: utc)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: false, coldRun: false, tempo: .song(atBPM: 80), in: step, at: slip)
        try journal.keepRunThrough(
            ReviewRun.Rating(
                kind: .review, ending: .stopped,
                slippedIn: ReviewRun.Part(id: verseID, name: "Verse")),
            ofRunAt: slip, in: step)
        if finished { try journal.finish(session, at: slip + 60, pausedSeconds: 0) }
        return session
    }
}

/// A part marked inside another: which a run over either counts for.
extension PartMissesTests {
    /// Song A's verse and chorus, and a hard bar marked inside the chorus.
    private static let hardBar = SectionID()
    private static let withAHardBar = PartsOfSong(
        song: songA,
        sections: [
            .init(id: verseID, seconds: 10...30), .init(id: chorusID, seconds: 30...50),
            .init(id: hardBar, seconds: 40...44),
        ],
        cleanToPass: 5)

    @Test func aLoopOverMostOfAPartCountsInItNotInASpotItsMiddleIsIn() throws {
        // Arrange: a miss on a loop over most of the chorus, its middle
        // in the hard bar
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 33...49, leeway: 2), by: sam, in: journal)

        // Act
        let misses = try journal.missesByPart(Self.withAHardBar, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [Self.chorusID: 1])
    }

    @Test func aLoopInAWayInLyingMostlyBeforeAnEdgeCountsInIt() throws {
        // Arrange: the way into the chorus, three seconds in the verse and
        // two in the chorus, and a miss on a loop in its chorus end
        let wayIn = SectionID()
        let song = PartsOfSong(
            song: songA,
            sections: [
                .init(id: Self.verseID, seconds: 10...30), .init(id: wayIn, seconds: 27...32),
                .init(id: Self.chorusID, seconds: 30...50),
            ],
            cleanToPass: 5)
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 30.5...31.5, leeway: 2), by: sam,
            in: journal)

        // Act
        let misses = try journal.missesByPart(song, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses == [wayIn: 1])
    }

    @Test func fiveCleanOverAPartPassTheSpotsInsideIt() throws {
        // Arrange: a miss on a loop inside the hard bar
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 41...43, leeway: 2), by: sam, in: journal)

        // Act: five clean over the whole chorus
        try Self.session(
            at: Self.noon + 60, Array(repeating: (true, Self.chorus), count: 5), by: sam,
            in: journal)
        let misses = try journal.missesByPart(Self.withAHardBar, for: sam, onDayOf: Self.noon)

        // Assert: played clean in context, the hard bar passed too
        #expect(misses.isEmpty)
    }

    @Test func fiveCleanOnALoopHoldingAPartPassIt() throws {
        // Arrange: a miss on a loop inside the hard bar
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.session(
            [(false, .loop)], over: RepLoop(seconds: 41...43, leeway: 2), by: sam, in: journal)

        // Act: five clean on a loop from a second before it to one after
        try Self.session(
            at: Self.noon + 60, Array(repeating: (true, .loop), count: 5),
            over: RepLoop(seconds: 39...45, leeway: 0.5), by: sam, in: journal)
        let misses = try journal.missesByPart(Self.withAHardBar, for: sam, onDayOf: Self.noon)

        // Assert
        #expect(misses.isEmpty)
    }
}

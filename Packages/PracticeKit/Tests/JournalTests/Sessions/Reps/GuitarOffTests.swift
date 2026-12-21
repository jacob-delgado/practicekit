import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()

/// A rep played with the guitar turned off, so the person played its
/// part: the last step before a song is ready is a clean cold run at full
/// speed that way, on two days.
@MainActor
struct GuitarOffTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400

    /// A finished session on `song` on day `day` from noon, its one step
    /// `step`: its cold run at `bpm`, clean unless `missed`, with the
    /// guitar `guitar`, then a warm clean rep at `warmBPM` with the guitar
    /// silent, if given.
    private static func play(
        _ song: SongID, coldRunAt bpm: Int, missed: Bool = false,
        guitar: GuitarPart = .silent, warmBPM: Int? = nil,
        step plan: SessionStep.Plan = .init(step: .song, minutes: 10),
        covering: RepCoverage = .wholeSong, day: Int, by person: Person, in journal: Journal
    ) throws {
        let date = noon + Double(day) * Self.day
        let session = try journal.startSession(
            for: person, song: song, steps: [plan], at: date)
        let step = try #require(session.orderedSteps.first)
        try journal.recordRep(
            clean: !missed, coldRun: true, tempo: .played(atBPM: bpm, in: step), guitar: guitar,
            covering: covering,
            in: step, at: date + 30)
        if let warmBPM {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .played(atBPM: warmBPM, in: step),
                guitar: .silent, in: step,
                at: date + 60)
        }
        try journal.finish(session, at: date + 600, pausedSeconds: 0)
    }

    /// `person`'s cold runs of `song` over the days played.
    private static func coldRuns(
        of song: SongID, for person: Person, in journal: Journal
    ) throws -> [ColdRunPoint] {
        try journal.coldRuns(
            for: person, in: DateInterval(start: noon - Self.day, duration: 10 * Self.day)
        )[song] ?? []
    }

    @Test func eachColdRunSaysWhetherTheGuitarWasOff() throws {
        // Arrange: clean with the guitar off; clean with it on; missed with
        // it off; and a warm rep with it off after a cold run with it on
        let journal = try Journal.inMemory(knowing: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(songA, coldRunAt: 100, day: 0, by: sam, in: journal)
        try Self.play(songA, coldRunAt: 110, guitar: .heard, day: 1, by: sam, in: journal)
        try Self.play(songA, coldRunAt: 120, missed: true, day: 2, by: sam, in: journal)
        try Self.play(
            songA, coldRunAt: 90, guitar: .heard, warmBPM: 140, day: 3, by: sam, in: journal)

        // Act
        let coldRuns = try Self.coldRuns(of: songA, for: sam, in: journal)

        // Assert
        #expect(coldRuns.map(\.guitar) == [.silent, .heard, .silent, .heard])
        #expect(coldRuns.map(\.isClean) == [true, true, false, true])
    }

    @Test func aPartsColdRunOrAnotherStepsIsNotTheSongs() throws {
        // Arrange: the whole song at 100; its chorus alone at 120; a scale
        // step in a session on it at 130
        let journal = try Journal.inMemory(knowing: songA)
        let chorus = try journal.section("Chorus", of: songA)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(songA, coldRunAt: 100, day: 0, by: sam, in: journal)
        try Self.play(
            songA, coldRunAt: 120,
            step: .init(step: .song, minutes: 10, item: .section(id: chorus)),
            covering: .section(id: chorus, name: "Chorus"), day: 1, by: sam, in: journal)
        try Self.play(
            songA, coldRunAt: 130, step: .init(step: .scale, minutes: 10), day: 2, by: sam,
            in: journal)

        // Act
        let coldRuns = try Self.coldRuns(of: songA, for: sam, in: journal)

        // Assert: the whole song's alone
        #expect(coldRuns.map(\.bpm) == [100])
    }

    @Test func eachPersonFindsTheirOwn() throws {
        // Arrange: Ana at 100 with the guitar off, Sam at 110 with it on,
        // on the same song
        let journal = try Journal.inMemory(knowing: songA)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(songA, coldRunAt: 100, day: 0, by: ana, in: journal)
        try Self.play(songA, coldRunAt: 110, guitar: .heard, day: 0, by: sam, in: journal)

        // Act
        let anas = try Self.coldRuns(of: songA, for: ana, in: journal)
        let sams = try Self.coldRuns(of: songA, for: sam, in: journal)

        // Assert
        #expect(anas.map(\.bpm) == [100] && anas.map(\.guitar) == [.silent])
        #expect(sams.map(\.bpm) == [110] && sams.map(\.guitar) == [.heard])
    }

    @Test func removingAPersonRemovesTheirGuitarOffReps() async throws {
        // Arrange: Ana's and Sam's cold runs with the guitar off
        let journal = try Journal.inMemory(knowing: songA)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        try Self.play(songA, coldRunAt: 100, day: 0, by: ana, in: journal)
        try Self.play(songA, coldRunAt: 110, day: 0, by: sam, in: journal)

        // Act
        try journal.beginRemoving(sam)
        try await journal.continueRemoval()

        // Assert: Ana's alone are left
        #expect(try journal.rowCounts()["RepRecord"] == 1)
        #expect(try Self.coldRuns(of: songA, for: ana, in: journal).map(\.guitar) == [.silent])
    }
}

import Foundation
@_spi(JournalInvariants) import Journal
import PracticeVocabulary
import Testing

/// The song "Harbor Road" names in these tests.
private let harborRoad = SongID()
/// The song "Morning Light" names in these tests.
private let morningLight = SongID()

/// A rep keeps what was played: a song's run its share of the song's full
/// speed, a scale's or a change's its metronome's BPM. So a correction of
/// a song's tempo is one fact of the song, and every run on it reads its
/// BPM anew, for everyone, while no row of history changes.
@MainActor
struct RepTempoTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)

    /// `person`'s session on `song` with one step of `step`, on `item`.
    private static func step(
        _ step: MethodStep, item: PracticeItem? = nil, on song: SongID = harborRoad,
        for person: Person, in journal: Journal
    ) throws -> SessionStep {
        let session = try journal.startSession(
            for: person, song: song, steps: [.init(step: step, minutes: 10, item: item)],
            at: noon)
        return try #require(session.orderedSteps.first)
    }

    @Test func aCorrectionChangesTheSongAloneAndEveryRunOnItReadsAnew() throws {
        // Arrange: Sam's and Ana's runs on Harbor Road at half speed, Ana's
        // scale to the metronome, Morning Light at 80, a goal at 80%
        let journal = try Journal.inMemory(knowing: harborRoad, morningLight)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let ana = try journal.addPerson(named: "Ana", role: .student)
        let sams = try Self.step(.song, for: sam, in: journal)
        let anas = try Self.step(.eyesClosed, for: ana, in: journal)
        let scale = try Self.step(.scale, item: .scale(id: "a-minor-1"), for: ana, in: journal)
        let other = try Self.step(.song, on: morningLight, for: sam, in: journal)
        for step in [sams, anas] {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(speed: 0.5), in: step, at: Self.noon)
        }
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .metronome(bpm: 120), in: scale, at: Self.noon)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 80), in: other, at: Self.noon)
        let goal = try journal.addGoal(
            .tempo(.speed(0.8), on: .song(harborRoad)), source: .person, for: sam, on: Self.noon)

        // Act: halved
        try journal.confirmTempo(50, ofSong: harborRoad)

        // Assert: half speed is still half speed; nothing else moved
        let reps = [sams, anas, scale, other].flatMap(\.orderedReps)
        #expect(reps.map(\.tempoBPM) == [25, 25, 120, 80])
        #expect(
            reps.map(\.tempo) == [
                .song(speed: 0.5), .song(speed: 0.5), .metronome(bpm: 120), .song(speed: 0.8),
            ])
        #expect(goal.aim == .tempo(.speed(0.8), on: .song(harborRoad)))
        #expect(try journal.invariantViolations() == [])
    }

    @Test func aRunOnASongWithNoTempoShowsABPMOnceOneIsConfirmed() throws {
        // Arrange: a song whose import found no tempo, a run at 75%
        let journal = try Journal(storage: .inMemory)
        try journal.begin(
            FoundSong(id: harborRoad, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID()))
        try journal.finish(harborRoad)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.step(.song, for: sam, in: journal)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 0.75), in: step, at: Self.noon)
        let before = step.orderedReps.map(\.tempoBPM)

        // Act
        try journal.confirmTempo(120, ofSong: harborRoad)

        // Assert
        #expect(before == [nil])
        #expect(step.orderedReps.map(\.tempoBPM) == [90])
    }

    /// An import again finds the tempo anew: a full speed not confirmed
    /// follows it, and a run at 75% still reads as 75%.
    @Test func aReanalysisLeavesEveryRunsShareAsItWas() throws {
        // Arrange: a run at 75 of 100
        let journal = try Journal.inMemory(knowing: harborRoad)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.step(.song, for: sam, in: journal)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(atBPM: 75), in: step, at: Self.noon)

        // Act: found at 120 this time
        try journal.updateFound(
            FoundSong(
                id: harborRoad, title: "Harbor Road", recordingSeconds: 180, stemsID: UUID(),
                foundTempoBPM: 120))

        // Assert
        #expect(step.orderedReps.map(\.tempo) == [.song(speed: 0.75)])
        #expect(step.orderedReps.map(\.tempoBPM) == [90])
    }

    /// A run to the click alone on a song keeps its share too: "72 of
    /// 92" becomes "36 of 46", not "72 of 46".
    @Test func aClickAloneRunKeepsItsShareThroughACorrection() throws {
        // Arrange: Harbor Road at 92, a run to the click alone at 72
        let journal = try Journal.inMemory(knowing: harborRoad)
        try journal.confirmTempo(92, ofSong: harborRoad)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.step(.song, for: sam, in: journal)
        try journal.recordRep(
            clean: true, coldRun: false, tempo: .song(speed: 72.0 / 92), covering: .clickAlone,
            in: step, at: Self.noon)

        // Act
        try journal.confirmTempo(46, ofSong: harborRoad)

        // Assert
        let rep = try #require(step.orderedReps.first)
        #expect(rep.tempoBPM == 36)
        #expect(rep.songTempo?.fullSpeedBPM == 46)
    }

    /// A song's step keeps a speed and a step on no song a metronome's
    /// BPM: the other kind is refused, and nothing is kept.
    @Test(arguments: [
        (MethodStep.scale, PracticeItem?.some(.scale(id: "a-minor-1")), RepTempo.song(speed: 0.8)),
        (.chordChanges, .change(id: "g-d"), .song(speed: 0.8)),
        (.song, nil, .metronome(bpm: 80)), (.eyesClosed, nil, .metronome(bpm: 80)),
    ])
    func aRepOfTheWrongKindOfTempoIsRefused(
        step kind: MethodStep, item: PracticeItem?, tempo: RepTempo
    ) throws {
        // Arrange
        let journal = try Journal.inMemory(knowing: harborRoad)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.step(kind, item: item, for: sam, in: journal)

        // Act & Assert
        #expect(throws: Journal.Failure.wrongKindOfTempo) {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: tempo, in: step, at: Self.noon)
        }
        #expect(step.orderedReps.isEmpty)
        #expect(try journal.invariantViolations() == [])
    }
}

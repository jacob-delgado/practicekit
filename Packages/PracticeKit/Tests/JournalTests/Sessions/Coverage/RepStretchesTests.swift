import Foundation
import Journal
import PracticeVocabulary
import Testing

/// The song "Song A" names in these tests.
private let songA = SongID()
/// Song A's verse and chorus, as the journal keeps them.
private let verseSection = SongSection(name: "Verse", start: 0, end: 30)
private let chorusSection = SongSection(name: "Chorus", start: 30, end: 45)

/// A session's reps step by step, in stretches played back to back over
/// the same of the song, as Today's goals and Progress read them.
@MainActor
struct RepStretchesTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let chorus = RepCoverage.section(
        id: chorusSection.id.uuidString, name: "Chorus")

    /// A journal that knows Song A, with its verse and chorus.
    private static func journal() throws -> Journal {
        let journal = try Journal.inMemory(knowing: songA)
        try journal.setSections(SongSections([verseSection, chorusSection]), of: songA)
        return journal
    }
    private static let riff = RepLoop(seconds: 62...68, leeway: 2)
    private static let solo = RepLoop(seconds: 120...130, leeway: 2)

    /// A session on Song A with `steps`, each with a clean warm rep at
    /// each of its tempos, covering what it says.
    private static func session(
        _ steps: [(plan: SessionStep.Plan, reps: [(bpm: Int, covering: RepCoverage)])],
        by person: Person, in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, song: songA, steps: steps.map(\.plan),
            at: noon)
        var time = noon
        for (step, played) in zip(session.orderedSteps, steps) {
            for rep in played.reps {
                time += 1
                try journal.recordRep(
                    clean: true, coldRun: false, tempo: .played(atBPM: rep.bpm, in: step),
                    covering: rep.covering,
                    in: step, at: time)
            }
        }
        try journal.finish(session, at: noon + 600, pausedSeconds: 0)
        return session
    }

    @Test func aStepsRepsGoInStretchesPlayedBackToBack() throws {
        // Arrange: a whole-song step looping the chorus and two bars, then
        // playing it all again, then a scale step
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(
            [
                (
                    .init(step: .song, minutes: 10),
                    [
                        (90, .wholeSong), (80, Self.chorus), (70, .loop), (92, .wholeSong),
                        (94, .wholeSong),
                    ]
                ),
                (
                    .init(step: .scale, minutes: 5, item: .scale(id: "c-major")),
                    [(60, .wholeSong)]
                ),
            ], by: sam, in: journal)

        // Act
        let stretches = journal.stretches(in: [session])

        // Assert: the whole song twice, apart; the scale's covers nothing
        // of the song
        #expect(stretches.map(\.coverage) == [.wholeSong, Self.chorus, .loop, .wholeSong, nil])
        #expect(
            stretches.map { $0.reps.compactMap(\.tempoBPM) } == [[90], [80], [70], [92, 94], [60]])
        #expect(stretches.map(\.step.order) == [0, 0, 0, 0, 1])
    }

    @Test func runsOverTwoLoopsBackToBackAreTwoStretchesEachWithItsSeconds() throws {
        // Arrange: three over one loop, the last nudged by a beat, then two
        // over another
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try journal.startSession(
            for: sam, song: songA,
            steps: [.init(step: .song, minutes: 10)], at: Self.noon)
        let step = try #require(session.orderedSteps.first)
        let nudged = RepLoop(seconds: 62.5...68.5, leeway: 2)
        for (offset, loop) in [Self.riff, Self.riff, nudged, Self.solo, Self.solo].enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempo: .song(atBPM: 80), covering: .loop, over: loop,
                in: step,
                at: Self.noon + Double(offset + 1))
        }
        try journal.finish(session, at: Self.noon + 600, pausedSeconds: 0)

        // Act
        let stretches = journal.stretches(in: [session])

        // Assert
        #expect(stretches.map(\.reps.count) == [3, 2])
        #expect(stretches.map(\.loop) == [Self.riff, Self.solo])
    }

    @Test func aRepOverASectionInAStepOnAnotherPartIsThatSections() throws {
        // Arrange: the verse looped in a step on the chorus
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = RepCoverage.section(id: verseSection.id.uuidString, name: "Verse")
        let session = try Self.session(
            [
                (
                    .init(
                        step: .song, minutes: 10, item: .section(id: chorusSection.id.uuidString)),
                    [(80, Self.chorus), (70, verse)]
                )
            ], by: sam, in: journal)

        // Act
        let stretches = journal.stretches(in: [session])

        // Assert
        #expect(stretches.map(\.coverage) == [Self.chorus, verse])
    }

    @Test func severalSessionsStretchesComeSessionBySession() throws {
        // Arrange: the chorus in one session, the whole song in the next
        let journal = try Self.journal()
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let first = try Self.session(
            [(.init(step: .song, minutes: 10), [(80, Self.chorus)])], by: sam, in: journal)
        let second = try Self.session(
            [(.init(step: .song, minutes: 10), [(90, .wholeSong)])], by: sam, in: journal)

        // Act
        let stretches = journal.stretches(in: [first, second])

        // Assert
        #expect(stretches.map(\.coverage) == [Self.chorus, .wholeSong])
        #expect(stretches.map { $0.step.session.id } == [first.id, second.id])
    }
}

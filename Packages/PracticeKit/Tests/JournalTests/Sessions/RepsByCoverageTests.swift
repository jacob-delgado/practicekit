import Foundation
import Journal
import Testing

/// A session's reps step by step, apart by what each covered of the song,
/// as Today's goals and Progress read them.
@MainActor
struct RepsByCoverageTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let chorus = RepCoverage.section(id: "chorus-id", name: "Chorus")

    /// A session on Song A with `steps`, each with a clean warm rep at
    /// each of its tempos, covering what it says.
    private static func session(
        _ steps: [(plan: SessionStep.Plan, reps: [(bpm: Int, covering: RepCoverage)])],
        by person: Person, in journal: Journal
    ) throws -> PracticeSession {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song A", steps: steps.map(\.plan),
            at: noon)
        var time = noon
        for (step, played) in zip(session.orderedSteps, steps) {
            for rep in played.reps {
                time += 1
                try journal.recordRep(
                    clean: true, coldRun: false, tempoBPM: rep.bpm, covering: rep.covering,
                    in: step, at: time)
            }
        }
        try journal.finish(session, at: noon + 600, pausedSeconds: 0)
        return session
    }

    @Test func aStepsRepsGoApartByWhatTheyCoveredInTheOrderPlayed() throws {
        // Arrange: a whole-song step looping the chorus and two bars, then
        // a scale step
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let session = try Self.session(
            [
                (
                    .init(kind: "song", minutes: 10),
                    [(90, .wholeSong), (80, Self.chorus), (70, .loop), (92, .wholeSong)]
                ),
                (
                    .init(kind: "scale", minutes: 5, title: "C Major", item: "c-major"),
                    [(60, .wholeSong)]
                ),
            ], by: sam, in: journal)

        // Act
        let groups = try journal.repsByCoverage(in: session)

        // Assert: the scale's covers nothing of the song
        #expect(groups.map(\.coverage) == [.wholeSong, Self.chorus, .loop, nil])
        #expect(groups.map { $0.reps.compactMap(\.tempoBPM) } == [[90, 92], [80], [70], [60]])
        #expect(groups.map(\.step.order) == [0, 0, 0, 1])
    }

    @Test func aRepRecordedOverASectionInAStepOnAnotherPartIsThatSections() throws {
        // Arrange: the verse looped in a step on the chorus
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let verse = RepCoverage.section(id: "verse-id", name: "Verse")
        let session = try Self.session(
            [
                (
                    .init(kind: "song", minutes: 10, title: "Song A, Chorus", item: "chorus-id"),
                    [(80, .wholeSong), (70, verse)]
                )
            ], by: sam, in: journal)

        // Act
        let groups = try journal.repsByCoverage(in: session)

        // Assert: no loop recorded is the step's part
        #expect(groups.map(\.coverage) == [Self.chorus, verse])
    }
}

import Foundation
import Journal
import Testing

/// A step's last runs over a plain loop, marked as the section the loop
/// was saved as, are charted as that section's.
@MainActor
struct LoopSavedAsSectionTests {
    private static let noon = Date(timeIntervalSince1970: 1_796_040_000)
    private static let day: TimeInterval = 86_400
    private static let loop = RepCoverage.loop

    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    /// A finished session on Song A at noon, its one step on the song,
    /// with a clean warm run at each of `bpms` covering `covering`: the
    /// step.
    private static func play(
        _ bpms: [Int], covering: [RepCoverage], by person: Person, in journal: Journal
    ) throws -> SessionStep {
        let session = try journal.startSession(
            for: person, plannedMinutes: 10, songPath: "Song A",
            steps: [.init(kind: "song", minutes: 10)], at: noon)
        let step = try #require(session.orderedSteps.first)
        for (offset, (bpm, coverage)) in zip(bpms, covering).enumerated() {
            try journal.recordRep(
                clean: true, coldRun: false, tempoBPM: bpm, covering: coverage, in: step,
                at: noon + Double(offset + 1))
        }
        try journal.finish(session, at: noon + 600, pausedSeconds: 0)
        return step
    }

    /// `person`'s held tempo lines around the day played.
    private static func lines(for person: Person, in journal: Journal) throws -> HeldTempoLines {
        try journal.heldTempoLines(
            for: person, in: DateInterval(start: noon - day, duration: 2 * day), inARow: 5,
            calendar: calendar)
    }

    @Test func runsOverALoopSavedAsASectionMakeItsLine() throws {
        // Arrange: five clean over a plain loop
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.play(
            Array(repeating: 90, count: 5), covering: Array(repeating: Self.loop, count: 5),
            by: sam, in: journal)

        // Act: the loop saved as Riff
        try journal.markLoopRuns(last: 5, of: step, asSection: "riff-id", named: "Riff")

        // Assert
        #expect(
            try Self.lines(for: sam, in: journal).sections["Song A"] == [
                SectionTempos(
                    id: "riff-id", name: "Riff",
                    days: [DayTempo(day: Self.calendar.startOfDay(for: Self.noon), bpm: 90)])
            ])
    }

    @Test func onlyTheLastRunsAreMarked() throws {
        // Arrange: five clean at 100 looping one passage, then five at 80
        // looping another
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.play(
            Array(repeating: 100, count: 5) + Array(repeating: 80, count: 5),
            covering: Array(repeating: Self.loop, count: 10), by: sam, in: journal)

        // Act: the second passage saved as Riff
        try journal.markLoopRuns(last: 5, of: step, asSection: "riff-id", named: "Riff")

        // Assert: held at 80, not the other passage's 100
        let riff = try Self.lines(for: sam, in: journal).sections["Song A"]?.first
        #expect(riff?.days.map(\.bpm) == [80])
    }

    @Test func aRunOverAnythingElseStaysAsItWas() throws {
        // Arrange: five clean of the whole song at 100, then five at 80
        // over a plain loop
        let journal = try Journal(url: nil)
        let sam = try journal.addPerson(named: "Sam", role: .student)
        let step = try Self.play(
            Array(repeating: 100, count: 5) + Array(repeating: 80, count: 5),
            covering: Array(repeating: .wholeSong, count: 5)
                + Array(repeating: Self.loop, count: 5),
            by: sam, in: journal)

        // Act: more runs than the loop's
        try journal.markLoopRuns(last: 10, of: step, asSection: "riff-id", named: "Riff")

        // Assert: the whole song's runs are still the song's
        let lines = try Self.lines(for: sam, in: journal)
        #expect(lines.songs["Song A"]?.map(\.bpm) == [100])
        #expect(lines.sections["Song A"]?.first?.days.map(\.bpm) == [80])
    }
}

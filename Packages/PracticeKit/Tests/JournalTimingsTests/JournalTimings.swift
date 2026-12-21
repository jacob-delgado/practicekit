import Foundation
import Journal
import PracticeVocabulary
import Testing

/// `just journal-timings` (the Journal guide, *Writes and reads*): each
/// screen's journal reads, timed on the person who works one song for
/// years, each run in a journal freshly opened on a copy of the seeded
/// decade, cold and then warm, with the write that follows them. Runs only
/// with `JOURNAL_TIMINGS` naming the folder to keep the seed in, in a
/// release build.
@MainActor
@Suite(.serialized, .enabled(if: timingsFolder != nil))
struct JournalTimings {
    static let folder = timingsFolder
    /// The bar a screen's wait is held to, on the main actor.
    static let barMilliseconds = 50.0
    /// Each figure is the least of this many runs.
    static let runs = 5

    /// A screen's figures: each the least of its runs.
    struct Row {
        let screen: String
        let cold: Double
        let longestTurn: Double
        let warm: Double
        let writeAfter: Double
    }

    @Test func eachScreensReadsOnAPersonWhoWorksOneSongForYears() async throws {
        // Arrange
        let seeded = try Self.seeded()

        // Act
        var rows: [Row] = []
        for screen in TimingScreens.all where Self.isTimed(screen) {
            rows.append(try await Self.time(screen, on: seeded))
        }

        // Assert: the decade is the shape the figures are quoted on
        let shape = try Shape(of: seeded)
        Self.report(rows, shape: shape)
        #expect(shape.concentratedSessions >= 900)
        #expect(shape.daysHeld >= 100)
        #expect(shape.learnedSongs == TimingSeed.Place.learned.count)
    }

    /// Whether `screen` is timed: every one, or with
    /// `JOURNAL_TIMINGS_SCREENS`, those whose names hold one of its
    /// comma-separated words.
    private static func isTimed(_ screen: TimingScreens.Screen) -> Bool {
        guard let wanted = ProcessInfo.processInfo.environment["JOURNAL_TIMINGS_SCREENS"] else {
            return true
        }
        return wanted.split(separator: ",").contains { screen.name.contains($0) }
    }

    /// The seeded decade for this journal version, seeded first if
    /// there is none.
    private static func seeded() throws -> URL {
        let folder = try #require(Self.folder)
        let seeded = folder.appending(path: "decade-v\(Journal.schemaVersion)")
        guard !FileManager.default.fileExists(atPath: seeded.path(percentEncoded: false)) else {
            return seeded
        }
        let seeding = folder.appending(path: "seeding")
        try removeIfThere(seeding)
        try FileManager.default.createDirectory(at: seeding, withIntermediateDirectories: true)
        let clock = ContinuousClock()
        let took = try clock.measure { try TimingSeed.seed(into: seeding) }
        // Let the seed's record of changes go, as a week's use would.
        _ = try Journal(storage: .folder(seeding), now: .now.addingTimeInterval(8 * 86_400))
        try FileManager.default.moveItem(at: seeding, to: seeded)
        print("Seeded the decade in \(took)")
        return seeded
    }

    /// `screen`'s least figures over ``runs`` runs, each on a fresh copy of
    /// `seeded`.
    private static func time(_ screen: TimingScreens.Screen, on seeded: URL) async throws -> Row {
        var (cold, warm) = ([TimingScreens.Turns](), [TimingScreens.Turns]())
        var writes: [Double] = []
        for _ in 0..<runs {
            let copy = seeded.deletingLastPathComponent().appending(path: "work")
            try removeIfThere(copy)
            try FileManager.default.copyItem(at: seeded, to: copy)
            let screens = try TimingScreens(opening: copy)
            cold.append(try await screen.read(screens))
            warm.append(try await screen.read(screens))
            let clock = ContinuousClock()
            writes.append(
                milliseconds(
                    try clock.measure {
                        try screens.journal.addGoal(
                            .words("Timed"), source: .person, for: screens.person,
                            on: screens.now)
                    }))
        }
        return Row(
            screen: screen.name, cold: cold.map(\.total).min() ?? 0,
            longestTurn: cold.map(\.longest).min() ?? 0, warm: warm.map(\.total).min() ?? 0,
            writeAfter: writes.min() ?? 0)
    }

    /// Prints the table, and keeps it beside the seed as `latest.md`.
    private static func report(_ rows: [Row], shape: Shape) {
        var loads = [Double](repeating: 0, count: 3)
        getloadavg(&loads, 3)
        let load = loads.map { String(format: "%.2f", $0) }.joined(separator: " ")
        var lines = [
            "Journal version \(Journal.schemaVersion); load \(load); least of \(runs) runs; ms.",
            shape.said, "",
            "| Screen | Cold | Longest turn | Warm | Write after | Over the bar |",
            "|---|---|---|---|---|---|",
        ]
        for row in rows {
            let figures = [row.cold, row.longestTurn, row.warm, row.writeAfter].map {
                String(format: "%.1f", $0)
            }
            let over = row.longestTurn > barMilliseconds ? "yes" : ""
            lines.append("| \(row.screen) | \(figures.joined(separator: " | ")) | \(over) |")
        }
        let table = lines.joined(separator: "\n")
        print(table)
        if let folder {
            do {
                try table.write(
                    to: folder.appending(path: "latest.md"), atomically: true, encoding: .utf8)
            } catch {
                print("The table wasn't kept: \(error)")
            }
        }
    }

    private static func removeIfThere(_ folder: URL) throws {
        guard FileManager.default.fileExists(atPath: folder.path(percentEncoded: false)) else {
            return
        }
        try FileManager.default.removeItem(at: folder)
    }

    static func milliseconds(_ duration: Duration) -> Double {
        Double(duration.components.seconds) * 1_000
            + Double(duration.components.attoseconds) / 1e15
    }
}

/// Where `just journal-timings` keeps the seed: nil runs nothing.
let timingsFolder = ProcessInfo.processInfo.environment["JOURNAL_TIMINGS"].map {
    URL(filePath: $0)
}

/// The concentrated person's history, as the decade seeded it.
@MainActor
struct Shape {
    let concentratedSessions: Int
    let daysHeld: Int
    let noTempoSessions: Int
    let learnedSongs: Int

    init(of seeded: URL) throws {
        let screens = try TimingScreens(opening: seeded)
        let (journal, person, now) = (screens.journal, screens.person, screens.now)
        let ever = DateInterval(start: .distantPast, end: now)
        let sessions = try journal.sessions(
            for: person, onSong: screens.concentrated, in: ever)
        concentratedSessions = sessions.count
        daysHeld =
            journal.heldTempoLines(of: sessions, inARow: TimingScreens.inARow)
            .songs[screens.concentrated]?.count ?? 0
        noTempoSessions = try journal.sessions(
            for: person, onSong: screens.noTempo, in: ever
        ).count
        learnedSongs = try journal.statuses(for: person).values.count(where: \.canPlay)
    }

    var said: String {
        "Ana: \(concentratedSessions) sessions on one song, held on \(daysHeld) days; "
            + "\(noTempoSessions) on a song of no tempo; \(learnedSongs) songs learned."
    }
}

extension TimingScreens {
    /// The screens of the journal in `folder`, opened now, for the
    /// decade's concentrated person.
    init(opening folder: URL) throws {
        let journal = try Journal(storage: .folder(folder))
        let titles = try journal.songTitles()
        let song = { (place: Int) in titles.first { $0.value == "Song \(place)" }?.key }
        self.init(
            journal: journal,
            person: try #require(try journal.people().first { $0.name == TimingSeed.names[0] }),
            concentrated: try #require(song(TimingSeed.Place.concentrated)),
            noTempo: try #require(song(TimingSeed.Place.noTempo)))
    }
}

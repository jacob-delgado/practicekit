import Foundation
import Journal
import PracticeVocabulary
import Testing

/// `just journal-timings` (the Journal guide, *Writes and reads*): each
/// screen's journal reads, timed on the person who works one song for
/// years, each run in a journal freshly opened on a fresh clone of the
/// seeded decade, cold and then warm, with the write that follows them.
/// Runs only with `JOURNAL_TIMINGS` naming the folder to keep the seed
/// in, in a release build. A local measurement, never part of
/// `just check` or CI: a wall clock moves with whatever else the Mac
/// does, so a run begun on a busy one isn't judged
/// (``TimingVerdict/judges(loadAtStart:cores:)``). What CI holds every
/// time is what each turn of a sliced read reads or writes, counted in
/// the journal's tests of each, and the verdict's rules
/// (`TimingVerdictTests`).
@MainActor
@Suite(.serialized, .enabled(if: timingsFolder != nil))
struct JournalTimings {
    static let folder = timingsFolder
    /// The bar each wait on the main actor is held to: a screen's
    /// longest read turn, and the write after its reads.
    nonisolated static let barMilliseconds = 50.0
    /// How many runs each figure is the least, or the median, of.
    static let runs = 5

    /// A screen's figures: cold, the least and the median; the longest
    /// turn of the median run, by its longest turn; warm, the least; and
    /// the write after, the median. A screen is judged on its medians: a
    /// least hides a run in two that waits longer, as the person waits.
    struct Row {
        let screen: String
        let cold: Double
        let coldMedian: Double
        let longestTurn: Double
        /// Which of the median run's turns was its longest.
        let longestPlace: String
        let warm: Double
        let writeAfter: Double

        /// The waits over the bar: "turn", "write", both or neither. The
        /// write after is a wait too: a read that leaves models in the
        /// writing context slows every save after it.
        var overTheBar: String {
            [("turn", longestTurn), ("write", writeAfter)]
                .filter { $0.1 > JournalTimings.barMilliseconds }.map(\.0).joined(separator: ", ")
        }

        /// The longer of its waits, which ``TimingVerdict`` judges.
        var longestWait: Double { max(longestTurn, writeAfter) }
    }

    @Test func eachScreensReadsOnAPersonWhoWorksOneSongForYears() async throws {
        // Arrange
        // The journal's own days, `Calendar.current`'s, then fall where the
        // seed's did, whatever zone the Mac is in.
        NSTimeZone.default = TimingSeed.timeZone
        let loadBefore = LoadAverage()
        let seeded = try await Self.current(Self.seeded())
        let shape = try Shape(of: try Self.clone(seeded))

        // Act
        var rows: [Row] = []
        for screen in TimingScreens.all(shape) where Self.isTimed(screen) {
            rows.append(try await Self.time(screen, on: seeded))
        }
        let open = try Self.timeTheOpen(on: seeded)

        // Assert: the decade is the shape the figures are quoted on, and
        // no screen's wait slowed past the bar or what it was known to
        Self.report(rows, open: open, shape: shape, load: (loadBefore, LoadAverage()))
        Self.judge(rows, loadBefore: loadBefore)
        #expect(!open.foundValuesOfANewerBuild)
        #expect(shape.concentratedSessions >= 850)
        #expect(shape.daysHeld >= 100)
        #expect(shape.daysAtFullSpeed >= 30)
        #expect(shape.learnedSongs == TimingSeed.Place.learned.count)
        #expect(shape.practicedToday >= 1)
        #expect(shape.ana.reviewed != nil)
        #expect(shape.sam.walked >= 3_000)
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

    /// The seeded decade for this journal's shape and seed, seeded first
    /// if there is none. By shape, not only version: a branch changes the
    /// shape before its version is raised, and a journal opened on a seed
    /// of another shape starts empty, as it never migrates.
    private static func seeded() throws -> URL {
        let folder = try #require(Self.folder)
        let shape = Journal.shape.fingerprint.prefix(12)
        let seeded = folder.appending(
            path: "decade-v\(Journal.schemaVersion)-\(shape)-s\(TimingSeed.version)")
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

    /// The seeded decade with every person's derived rows as this build's
    /// folds build them: a clone of `seeded`, each person whose rows
    /// other folds built rebuilt there once, as the app rebuilds them as
    /// it next opens, kept beside the seed by the folds' fingerprint, so
    /// a change of the folds never needs the decade seeded again.
    private static func current(_ seeded: URL) async throws -> URL {
        let current = seeded.deletingLastPathComponent().appending(
            path: "\(seeded.lastPathComponent)-f\(folds)")
        guard !FileManager.default.fileExists(atPath: current.path(percentEncoded: false)) else {
            return current
        }
        let rebuilding = try clone(seeded)
        try await rebuildEveryone(in: rebuilding)
        // Let the rebuild's record of changes go, as a week's use would.
        _ = try Journal(storage: .folder(rebuilding), now: .now.addingTimeInterval(8 * 86_400))
        try FileManager.default.moveItem(at: rebuilding, to: current)
        return current
    }

    /// Rebuilds the derived rows of each person in the journal in
    /// `folder` whose rows other folds built.
    private static func rebuildEveryone(in folder: URL) async throws {
        let journal = try Journal(storage: .folder(folder))
        for person in try journal.people() where !journal.derivedFactsAreCurrent(for: person) {
            try await journal.rebuildDerivedFacts(for: person)
        }
    }

    /// The start of the fingerprint of this build's folds.
    private static var folds: Substring { Journal.derivedFactsFingerprint.prefix(12) }

    /// A fresh APFS clone of `seeded`, each file cloned (`clonefile`),
    /// never copied: a file no read has touched since reads as cold as at
    /// the day's first launch, and the seed itself is never opened, so
    /// every run reads the same bytes. Each in a folder of its own, as
    /// the last clone's journal may still be open; earlier ones go.
    private static func clone(_ seeded: URL) throws -> URL {
        let clones = seeded.deletingLastPathComponent().appending(path: "clones")
        try removeIfThere(clones)
        let work = clones.appending(path: UUID().uuidString)
        try clone(seeded, into: work)
        return work
    }

    /// Clones each file of `seeded` into `work`, a new folder.
    private static func clone(_ seeded: URL, into work: URL) throws {
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let names = try FileManager.default.contentsOfDirectory(
            atPath: seeded.path(percentEncoded: false))
        for name in names {
            let source = seeded.appending(path: name).path(percentEncoded: false)
            let target = work.appending(path: name).path(percentEncoded: false)
            guard clonefile(source, target, 0) == 0 else {
                throw CloneFailed(file: name, code: errno)
            }
        }
    }

    /// A file of the seed that couldn't be cloned, with `errno`.
    struct CloneFailed: Error {
        let file: String
        let code: Int32
    }

    /// `screen`'s figures over ``runs`` runs, each on a fresh clone of
    /// `seeded`.
    private static func time(_ screen: TimingScreens.Screen, on seeded: URL) async throws -> Row {
        var (cold, warm) = ([TimingScreens.Turns](), [TimingScreens.Turns]())
        var writes: [Double] = []
        for _ in 0..<runs {
            let screens = try TimingScreens(opening: try clone(seeded), for: screen.scene)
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
        let byLongest = cold.sorted { $0.longest < $1.longest }
        let medianRun = byLongest.isEmpty ? TimingScreens.Turns() : byLongest[byLongest.count / 2]
        return Row(
            screen: screen.name, cold: cold.map(\.total).min() ?? 0,
            coldMedian: median(cold.map(\.total)), longestTurn: medianRun.longest,
            longestPlace: medianRun.longestPlace, warm: warm.map(\.total).min() ?? 0,
            writeAfter: median(writes))
    }

    /// The journal's open, as at the day's first launch, each cold: the
    /// first after another build kept the journal, as after an update,
    /// which counts each stored enum's column for values of a newer
    /// build; every other, after this build's own, which counts none; and
    /// the count alone.
    struct OpenRow {
        let afterAnotherBuild: [Double]
        let afterThisBuild: [Double]
        let check: [Double]
        let foundValuesOfANewerBuild: Bool

        var said: String {
            let figures = { (values: [Double]) in
                String(
                    format: "%.1f least, %.1f median", values.min() ?? 0,
                    JournalTimings.median(values))
            }
            return "The journal's open, cold: the first after another build kept it, as after "
                + "an update, which counts the rows of each stored enum's column for values of "
                + "a newer build: \(figures(afterAnotherBuild)); every other, after this "
                + "build's own: \(figures(afterThisBuild)); the count alone: \(figures(check))."
        }
    }

    /// The open's figures over ``runs`` runs, each on a fresh clone of
    /// `seeded` once this build has kept it, its version file naming
    /// another build's values for the first after another build; the
    /// count's on a clone of its own.
    private static func timeTheOpen(on seeded: URL) throws -> OpenRow {
        let kept = seeded.deletingLastPathComponent().appending(path: "kept by this build")
        try removeIfThere(kept)
        try clone(seeded, into: kept)
        _ = try Journal(storage: .folder(kept))
        #expect(try version(in: kept).hasSuffix("values \(Journal.knownValuesFingerprint)\n"))
        var (afterAnotherBuild, afterThisBuild, checks) = ([Double](), [Double](), [Double]())
        var found = false
        for _ in 0..<runs {
            let updated = try clone(kept)
            try nameAnotherBuildsValues(in: updated)
            afterAnotherBuild.append(try timeOpening(updated))
            afterThisBuild.append(try timeOpening(try clone(kept)))
            let checked = try Journal.timedNewerValuesCheck(
                inStoreAt: try clone(seeded).appending(path: "journal.store"))
            checks.append(milliseconds(checked.took))
            found = found || checked.holdsThem
        }
        // A copy of the seed, which the next run would remove first.
        try removeIfThere(kept)
        return OpenRow(
            afterAnotherBuild: afterAnotherBuild, afterThisBuild: afterThisBuild, check: checks,
            foundValuesOfANewerBuild: found)
    }

    /// How long the journal in `folder` took to open, in milliseconds.
    private static func timeOpening(_ folder: URL) throws -> Double {
        milliseconds(try ContinuousClock().measure { _ = try Journal(storage: .folder(folder)) })
    }

    /// The text of the version file in `folder`.
    private static func version(in folder: URL) throws -> String {
        try String(contentsOf: folder.appending(path: "journal.version"), encoding: .utf8)
    }

    /// Rewrites the version file in `folder` as another build of this
    /// version and shape would leave it, naming the values it knows.
    private static func nameAnotherBuildsValues(in folder: URL) throws {
        let lines = try version(in: folder).split(separator: "\n").filter {
            !$0.hasPrefix("values ")
        }
        let text =
            (lines + ["values \(String(repeating: "f", count: 64))"])
            .joined(separator: "\n") + "\n"
        try text.write(
            to: folder.appending(path: "journal.version"), atomically: true, encoding: .utf8)
    }

    nonisolated static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// Prints the table, and keeps it beside the seed as `latest.md`.
    private static func report(
        _ rows: [Row], open: OpenRow, shape: Shape,
        load: (before: LoadAverage, after: LoadAverage)
    ) {
        var lines = [
            "Journal version \(Journal.schemaVersion), seed \(TimingSeed.version), folds "
                + "\(folds), in \(TimingSeed.timeZone.identifier); ms; least and median of "
                + "\(runs) runs.",
            "Load average (1, 5, 15 min): \(load.before.said) at the start, "
                + "\(load.after.said) at the end.",
            "Cold: a fresh context on a cold file, a fresh APFS clone of the seed, as at the "
                + "day's first launch; its longest turn is the median run's, by that turn. "
                + "Warm: the same context, read again, the least. The write after: the median.",
            "Over the bar: the longest turn (\"turn\") or the write after (\"write\") over "
                + "\(Int(barMilliseconds)) ms, each a wait on the main actor. Which turn was "
                + "the longest follows it, \"3 of 140\", where there were several. A screen "
                + "over it fails the run unless TimingVerdict.known lists it, and one listed "
                + "fails once it grows past its figure there by a quarter, or comes under.",
        ]
        lines +=
            shape.said + [
                "",
                "| Screen | Cold file and fresh context | Median | Longest turn, median run "
                    + "| Warm | Write after, median | Over the bar |",
                "|---|---|---|---|---|---|---|",
            ]
        for row in rows {
            var figures = [row.cold, row.coldMedian, row.longestTurn, row.warm, row.writeAfter]
                .map { String(format: "%.1f", $0) }
            if !row.longestPlace.isEmpty { figures[2] += " (\(row.longestPlace))" }
            lines.append(
                "| \(row.screen) | \(figures.joined(separator: " | ")) "
                    + "| \(row.overTheBar) |")
        }
        lines += ["", open.said]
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

extension JournalTimings {
    /// Records each of `rows` the verdict fails, unless the run began with
    /// the Mac busy, at `loadBefore` (``TimingVerdict/judges(loadAtStart:cores:)``):
    /// then says why it isn't judged.
    static func judge(_ rows: [Row], loadBefore: LoadAverage) {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        guard TimingVerdict.judges(loadAtStart: loadBefore.lastMinute, cores: cores) else {
            print(
                "Not judged: the load was \(loadBefore.said) as the run began, over half this "
                    + "Mac's \(cores) cores. Run it again with the Mac quieter.")
            return
        }
        for problem in TimingVerdict().problems(in: rows.map { ($0.screen, $0.longestWait) }) {
            Issue.record(Comment(rawValue: problem.said))
        }
    }
}

/// The Mac's load average over 1, 5 and 15 minutes, as read: what the
/// figures were measured under.
struct LoadAverage {
    let minutes: [Double]

    init() {
        var loads = [Double](repeating: 0, count: 3)
        getloadavg(&loads, 3)
        minutes = loads
    }

    /// The load over the last minute.
    var lastMinute: Double { minutes[0] }

    var said: String { minutes.map { String(format: "%.2f", $0) }.joined(separator: " ") }
}

extension TimingScreens {
    /// The screens of the journal in `folder`, opened now, for `scene`:
    /// nothing is read before the clock starts but who the person is.
    init(opening folder: URL, for scene: Scene) throws {
        let journal = try Journal(storage: .folder(folder))
        self.init(
            journal: journal,
            person: try #require(try journal.people().first { $0.name == scene.person }),
            song: scene.song, reviewed: scene.reviewed, now: scene.now)
    }
}

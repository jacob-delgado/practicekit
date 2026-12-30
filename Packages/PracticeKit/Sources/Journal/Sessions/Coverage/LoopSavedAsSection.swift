import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Marks every run of `person`'s over a plain loop of `song` over the
    /// same passage as `seconds`, each by its own leeway, as covering the
    /// section `sectionID` names: a loop since saved as that section, so
    /// its runs are charted as the section's, earlier days' too. A run is
    /// `song`'s when its step played it: a review plays the song it
    /// reviews, whatever the session's. A span of days a write, newest
    /// first, so the runs of a session under way are marked in the first:
    /// each write marks its days' runs and folds the summaries of their
    /// ended sessions' days afresh, so each stands on its own; years of a
    /// song's runs marked in one write held the main actor for seconds.
    /// Between writes `between` runs. A span is `daysASlice` days, or
    /// about ``SliceSize/aim``'s worth. A long write, which leaving waits
    /// for (``longWritesEnded()``), so only a crash leaves one part-way;
    /// one write again would keep the days' folding in its turn, 250 ms
    /// for a loop played on 120 days. A section not of `song` is refused
    /// (``Failure/sectionUnknown``) before any run is marked; one removed,
    /// before or during, with none of its runs marked yet, ends the
    /// marking, as no run is left to make its line, so Try Again ends
    /// too. Throws
    /// `CancellationError` once its task is cancelled or `person`'s
    /// removal begins: the runs of the days it hadn't reached stay the
    /// loop's.
    public func markLoopRuns(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        asSection sectionID: SectionID, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }
    ) async throws {
        try await markLoopRuns(
            over: seconds, ofSong: song, for: person, asSection: sectionID,
            daysASlice: daysASlice, between: between, fetched: { _ in })
    }

    /// ``markLoopRuns(over:ofSong:for:asSection:daysASlice:between:)``,
    /// telling `fetched` how many runs over a loop each write fetched,
    /// for a test to count: its span's alone, never the person's whole
    /// history filtered after.
    package func markLoopRuns(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        asSection sectionID: SectionID, daysASlice: Int? = nil,
        between: () async throws -> Void = { await Task.yield() }, fetched: (Int) -> Void
    ) async throws {
        guard try sectionRecord(sectionID) != nil else { return }
        guard try sectionRecord(sectionID, of: try record(of: song)) != nil else {
            throw Failure.sectionUnknown
        }
        try await writeAtLength(of: person) { read in
            var spans = try LoopRunSpans(of: person, daysASlice: daysASlice, in: readingContext())
            while let days = spans.next() {
                try read.checkCancellation()
                let began = ContinuousClock.now
                let isMarked = try write {
                    // Removed since, with none of its runs marked.
                    guard let section = try sectionRecord(sectionID, of: try record(of: song))
                    else { return false }
                    let loop = LoopRuns(over: seconds, ofSong: song, for: person, on: days)
                    let ended = try loop.mark(as: section, in: context, fetched: fetched)
                    try rederive(person, on: ended)
                    return true
                }
                guard isMarked else { return }
                spans.adjust(took: ContinuousClock.now - began)
                try await between()
            }
        }
    }
}

/// A person's runs over a plain loop of a song, on a span of days.
@MainActor
private struct LoopRuns {
    let seconds: ClosedRange<Double>
    let song: SongID
    let person: PersistentIdentifier
    let days: Range<Int>

    /// `person`'s runs over `seconds` of `song` on `days`, ``DayNumber``
    /// raw values.
    init(
        over seconds: ClosedRange<Double>, ofSong song: SongID, for person: Person,
        on days: Range<Int>
    ) {
        self.seconds = seconds
        self.song = song
        self.person = person.persistentModelID
        self.days = days
    }

    /// Marks each as covering `section`, in `context`, telling `fetched`
    /// how many runs over a loop it fetched; returns the days of their
    /// ended sessions, whose summaries change.
    func mark(
        as section: SectionRecord, in context: ModelContext, fetched: (Int) -> Void
    ) throws -> Set<DayNumber> {
        let (id, first, end) = (person, days.lowerBound, days.upperBound)
        let loop = RepCoverage.Kind.loop.rawValue
        let reps = try context.fetch(
            FetchDescriptor<RepRecord>(
                predicate: #Predicate {
                    $0.step.session.person.persistentModelID == id
                        && $0.step.session.dayValue >= first && $0.step.session.dayValue < end
                        && $0.coverageValue == loop
                }))
        fetched(reps.count)
        var ended: Set<DayNumber> = []
        for rep in reps where rep.step.playedSong?.songID == song {
            guard rep.loop?.isSame(as: seconds) == true else { continue }
            rep.cover(.section, section: section)
            if rep.step.session.endedAt != nil { ended.insert(rep.step.session.day) }
        }
        return ended
    }
}

/// The spans of days a loop's runs are marked a write at a time, newest
/// first, from the person's newest session's day to their oldest's.
@MainActor
private struct LoopRunSpans {
    private let fixedSpan: Int?
    /// The oldest day there is, a raw value; nil with no session.
    private let oldest: Int?
    /// The day after the next span's last.
    private var cursor: Int?
    private var span = DaySpan(days: 8)

    /// The spans of `person`'s session days, `daysASlice` days each, or
    /// as long as ``SliceSize/aim`` allows, their edges read in `reading`.
    init(of person: Person, daysASlice: Int?, in reading: ModelContext) throws {
        fixedSpan = daysASlice
        oldest = try Self.edge(of: person.persistentModelID, newest: false, in: reading)
        cursor = try Self.edge(of: person.persistentModelID, newest: true, in: reading).map {
            $0 + 1
        }
    }

    /// The next span's days, newest first; nil past the oldest.
    mutating func next() -> Range<Int>? {
        guard let end = cursor, let oldest, end > oldest else { return nil }
        let days = max(end - (fixedSpan ?? span.days), oldest)..<end
        cursor = days.lowerBound
        return days
    }

    /// Sizes the next span by how long the write of one took.
    mutating func adjust(took: Duration) {
        span.adjust(took: took)
    }

    /// The day of the person `personID`'s newest or oldest session, under
    /// way or not, a raw value; nil with none.
    private static func edge(
        of personID: PersistentIdentifier, newest: Bool, in reading: ModelContext
    ) throws -> Int? {
        var session = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.dayValue, order: newest ? .reverse : .forward)])
        session.fetchLimit = 1
        session.propertiesToFetch = [\.dayValue]
        return try reading.fetch(session).first?.dayValue
    }
}

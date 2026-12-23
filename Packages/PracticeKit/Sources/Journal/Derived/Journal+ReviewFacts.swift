import Foundation
import PracticeVocabulary
import SwiftData

extension Journal {
    /// Each song `person` placed, its whole reviews since it last came
    /// into Can play, in ended sessions, as kept: none for a song that
    /// never came into it; for one that has left it, what was kept until
    /// it left, for a reader to leave out by its status.
    /// Throws ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func reviewFacts(of person: Person) throws -> [SongID: ReviewFacts] {
        try checkDerivedFactsCurrent(of: person)
        return Dictionary(
            try progress(of: person).map { ($0.songID, $0.reviewFacts) },
            uniquingKeysWith: { first, _ in first })
    }

    /// How `person`'s whole reviews of each song in Can play went lately,
    /// as Today orders their reviews: what its progress keeps of ended
    /// sessions, counted on with the runs of the person's sessions still
    /// open (``ReviewFold/continue(_:with:since:)``), which are newer
    /// than every ended one's, as a person's sessions never overlap. A
    /// row a song, the newest sessions until an ended one, and an open
    /// session's few steps, never a history.
    /// Throws ``Failure/derivedFactsUpdating`` while they are rebuilt.
    public func wholeReviews(of person: Person) throws -> [SongID: ReviewFacts] {
        try checkDerivedFactsCurrent(of: person)
        let reading = readingContext()
        let personID = person.persistentModelID
        let open = try Self.openSessions(of: personID, in: reading)
        let openRuns = Dictionary(
            grouping: try Self.reviewSteps(inSessions: open, in: reading)
                .compactMap(RunFacts.init(keptIn:)),
            by: \.song)
        var reviews: [SongID: ReviewFacts] = [:]
        for row in try progress(of: person) where row.status.canPlay {
            let (kept, since) = (row.reviewFacts, row.cameIntoCanPlayAt)
            let runs = (openRuns[row.songID] ?? []).sorted { $0.playedAt < $1.playedAt }
            // An open run no newer than the last review kept would be a
            // session begun before an ended one: the person lock rules it
            // out, so what is kept stands.
            reviews[row.songID] =
                ReviewFold.canContinue(kept, with: runs, since: since)
                ? ReviewFold.continue(kept, with: runs, since: since) : kept
        }
        return reviews
    }

    /// The sessions of the person `personID` still open: the newest, as
    /// a person's sessions never overlap, read newest first by their
    /// (person, startedAt) index until the first ended, a row or two,
    /// where asking for those with no end looks at every session of the
    /// person; all of them, in the rare page that holds no ended one.
    private static func openSessions(
        of personID: PersistentIdentifier, in context: ModelContext
    ) throws -> [PersistentIdentifier] {
        var newest = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        newest.fetchLimit = 4
        newest.propertiesToFetch = [\.endedAt]
        let sessions = try context.fetch(newest)
        let open = sessions.prefix { $0.endedAt == nil }
        guard open.count == newest.fetchLimit else { return open.map(\.persistentModelID) }
        return try context.fetchIdentifiers(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID && $0.endedAt == nil
                }))
    }

    /// The review steps that review a song among the sessions `ids`,
    /// with their reps, in one fetch beside the sessions' own ids, read
    /// in `context`.
    private static func reviewSteps(
        inSessions ids: [PersistentIdentifier], in context: ModelContext
    ) throws -> [SessionStep] {
        let review = MethodStep.review.rawValue
        var steps = FetchDescriptor<SessionStep>(
            predicate: #Predicate {
                ids.contains($0.session.persistentModelID) && $0.stepValue == review
                    && $0.reviewedSong != nil
            })
        steps.relationshipKeyPathsForPrefetching = [\.reps]
        return try context.fetch(steps)
    }

    /// How `person`'s runs through `song` went, as a session's start
    /// reads them: its whole reviews since it came into Can play, as its
    /// progress keeps them (none while it isn't there), and its latest
    /// run through, of any kind, found on the newest day the song was
    /// run through, by its day summary, among that day's sessions. A few
    /// rows, never a history: the newest is by the day, as every reader
    /// of the summaries takes it. Throws ``Failure/derivedFactsUpdating``
    /// while they are rebuilt.
    public func songReviews(of song: SongID, for person: Person) throws -> SongReviews {
        try checkDerivedFactsCurrent(of: person)
        guard let record = try existingRecord(of: song) else { return .none }
        let (personID, recordID) = (person.persistentModelID, record.persistentModelID)
        let progress = try progressRows(ofSong: recordID, for: personID).first
        let whole = progress.flatMap { $0.status.canPlay ? $0.reviewFacts : nil } ?? .none
        return SongReviews(
            latest: try latestRunThrough(of: recordID, for: personID),
            lastReviewed: whole.lastWholeReviewAt, stoppedInARow: whole.stoppedInARow)
    }

    /// The latest run through of the song whose record is `recordID` in
    /// the person `personID`'s sessions on the newest day they ran it
    /// through.
    private func latestRunThrough(
        of recordID: PersistentIdentifier, for personID: PersistentIdentifier
    ) throws -> ReviewRun? {
        let reading = readingContext()
        var newest = FetchDescriptor<SongDaySummary>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.song.persistentModelID == recordID
                    && $0.ranThrough
            },
            sortBy: [SortDescriptor(\.dayValue, order: .reverse)])
        newest.fetchLimit = 1
        guard let day = try reading.fetch(newest).first?.dayValue else { return nil }
        var daysSessions = Self.endedSessions(of: personID, on: .days([day]))
        // Ids alone take no order: SwiftData refuses one asked of them.
        daysSessions.sortBy = []
        let sessions = try reading.fetchIdentifiers(daysSessions)
        // The day's few review steps found by their sessions; the song,
        // an optional link, is told apart here, never sought.
        return try Self.reviewSteps(inSessions: sessions, in: reading)
            .filter { $0.reviewedSong?.persistentModelID == recordID }
            .compactMap { $0.runThrough?.run }.max { $0.playedAt < $1.playedAt }
    }

    /// How many sessions a page of a song's reviews read from scratch
    /// takes: a few weeks of daily practice, as Today's walk takes.
    private static let reviewFactsPage = 25

    /// Counts the whole reviews `session` kept on, as it ends, for each
    /// song it reviewed that `session`'s person placed: on from what each
    /// keeps (``ReviewFold/continue(_:with:since:)``), its runs being the
    /// newest. Where they may not be (an ended session of the person's
    /// begun after it, or a run no newer than the last review kept), the
    /// song is counted afresh instead. Nothing for someone being removed.
    func countReviews(endedWith session: PracticeSession) throws {
        let person = session.person
        guard try !idsOfPeopleRemoved().contains(person.id) else { return }
        let reviewed = Dictionary(
            grouping: session.orderedSteps.filter { $0.runThrough != nil },
            by: \.reviewedSong)
        guard reviewed.keys.contains(where: { $0 != nil }) else { return }
        let endedSince = try hasEndedSession(of: person, begunAfter: session.startedAt)
        for case (let song?, let steps) in reviewed {
            let runs = RunFacts.oldestFirst(in: steps)
            for progress in try progressRows(of: song, for: person) {
                let (kept, since) = (progress.reviewFacts, progress.cameIntoCanPlayAt)
                if endedSince || !ReviewFold.canContinue(kept, with: runs, since: since) {
                    try refreshReviewFacts(of: progress)
                } else {
                    progress.apply(ReviewFold.continue(kept, with: runs, since: since))
                }
            }
        }
    }

    /// Counts `person`'s whole reviews of `song` afresh, on each of their
    /// rows of it: a run through rated again after its session ended, or
    /// a review moved off or onto it. Nothing for someone being removed.
    func refreshReviewFacts(of song: SongRecord, for person: Person) throws {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return }
        for progress in try progressRows(of: song, for: person) {
            try refreshReviewFacts(of: progress)
        }
    }

    /// Forgets the whole reviews every row of `person`'s keeps: a
    /// rebuild's start, which counts them on from none.
    func forgetReviewFacts(of person: Person) throws {
        for row in try progress(of: person) where row.reviewFacts != .none { row.apply(.none) }
    }

    /// Counts the whole reviews among `runs`, oldest first, on from what
    /// `person`'s rows of their songs keep: a rebuild's slice, the slices
    /// before it counted, so counting on from none over every slice in
    /// turn is the fold from scratch. A row it can't count on is counted
    /// afresh instead: one a write between two slices counted afresh,
    /// which holds a review newer than these runs, or one of a session
    /// whose day came before an earlier session's, across a date line.
    /// Nothing for someone being removed.
    func countReviews(on runs: [RunFacts], for person: Person) throws {
        guard try !idsOfPeopleRemoved().contains(person.id) else { return }
        for (song, own) in Dictionary(grouping: runs, by: \.song) {
            // A run's song is its review step's record, so it has one.
            guard let record = try existingRecord(of: song) else { continue }
            for row in try progressRows(of: record, for: person) {
                let (kept, since) = (row.reviewFacts, row.cameIntoCanPlayAt)
                if ReviewFold.canContinue(kept, with: own, since: since) {
                    row.apply(ReviewFold.continue(kept, with: own, since: since))
                } else {
                    try refreshReviewFacts(of: row)
                }
            }
        }
    }

    /// Counts `progress`'s whole reviews as it comes into Can play at
    /// `date`: none, when every session of its person ended before that
    /// moment, as their newest did; afresh otherwise.
    func countReviewsComingIntoCanPlay(_ progress: SongProgress, at date: Date) throws {
        let personID = progress.person.persistentModelID
        var newest = FetchDescriptor<PracticeSession>(
            predicate: #Predicate { $0.person.persistentModelID == personID },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        newest.fetchLimit = 1
        guard let session = try context.fetch(newest).first else { return progress.apply(.none) }
        if let ended = session.endedAt, ended < date { return progress.apply(.none) }
        try refreshReviewFacts(of: progress)
    }

    /// Counts `progress`'s whole reviews afresh, from its person's ended
    /// sessions.
    func refreshReviewFacts(of progress: SongProgress) throws {
        progress.apply(try reviewFactsFromScratch(of: progress))
    }

    /// `progress`'s whole reviews, folded from scratch.
    func reviewFactsFromScratch(of progress: SongProgress) throws -> ReviewFacts {
        try reviewFactsFromScratch(
            of: progress.song.persistentModelID, for: progress.person,
            since: progress.cameIntoCanPlayAt)
    }

    /// `person`'s whole reviews of the song whose record is `songID`
    /// since `since`, folded from
    /// scratch: their ended sessions read newest first by their start, a
    /// page at a time, through the person's index, each page's review
    /// steps read beside them, until no older run can change the facts.
    /// A session ends before the person's next begins, its runs within
    /// it, so every run of a session not read yet is older than the
    /// oldest start read; the walk never asks a review step for its song,
    /// a link no index finds.
    private func reviewFactsFromScratch(
        of songID: PersistentIdentifier, for person: Person, since: Date?
    ) throws -> ReviewFacts {
        guard since != nil else { return .none }
        let wanted = SessionsWanted(
            of: person, in: DateInterval(start: .distantPast, end: .distantFuture))
        let grown = sessionsGrownInThisWrite()
        var steps: [SessionStep] = []
        try readNewestFirst(
            Self.reviewFactsPage, at: \.startedAt, fetch: wanted.newestFirst(past:)
        ) { sessions in
            steps += try reviewSteps(in: sessions, grown: grown).filter {
                $0.reviewedSong?.persistentModelID == songID
            }
            guard let oldest = sessions.last?.startedAt else { return .stop }
            let runs = steps.compactMap(RunFacts.init(keptIn:))
            return ReviewFold.isSettled(runs, since: since, past: oldest) ? .stop : .goOn
        }
        return ReviewFold.fromScratch(
            newestFirst: RunFacts.oldestFirst(in: steps).reversed(), since: since)
    }

    /// The review steps of `sessions` that review a song, with their
    /// reps, in one fetch beside the sessions' own ids; those of a session
    /// in `grown`, which this write grew (``sessionsGrownInThisWrite()``),
    /// as they are in hand.
    private func reviewSteps(
        in sessions: [PracticeSession], grown: [PersistentIdentifier: PracticeSession]
    ) throws -> [SessionStep] {
        let (inHand, others) = (
            sessions.filter { grown[$0.persistentModelID] != nil },
            sessions.filter { grown[$0.persistentModelID] == nil }
        )
        return try Self.reviewSteps(inSessions: others.map(\.persistentModelID), in: context)
            + inHand.flatMap(\.orderedSteps).filter {
                $0.step == .review && $0.reviewedSong != nil
            }
    }

    /// Whether `person` has an ended session begun after `start`: one
    /// row at most, through the person's (person, start) index.
    private func hasEndedSession(of person: Person, begunAfter start: Date) throws -> Bool {
        let personID = person.persistentModelID
        var later = FetchDescriptor<PracticeSession>(
            predicate: #Predicate {
                $0.person.persistentModelID == personID && $0.startedAt > start
                    && $0.endedAt != nil
            })
        later.fetchLimit = 1
        return try context.fetchCount(later) > 0
    }

    /// `person`'s rows of `song`, by their two links: one, unless a rule
    /// is broken.
    private func progressRows(of song: SongRecord, for person: Person) throws -> [SongProgress] {
        try progressRows(ofSong: song.persistentModelID, for: person.persistentModelID)
    }

    /// The person `personID`'s rows of the song whose record is
    /// `recordID`, by their two links.
    func progressRows(
        ofSong recordID: PersistentIdentifier, for personID: PersistentIdentifier
    ) throws -> [SongProgress] {
        return try context.fetch(
            FetchDescriptor<SongProgress>(
                predicate: #Predicate {
                    $0.person.persistentModelID == personID
                        && $0.song.persistentModelID == recordID
                }))
    }
}

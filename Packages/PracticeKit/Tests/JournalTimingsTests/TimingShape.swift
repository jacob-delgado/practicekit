import Foundation
import Journal
import Practice
import PracticeVocabulary
import Testing

/// The decade as seeded, read once on a clone of its own before anything
/// is timed: the moments and songs each screen is timed at, and what the
/// figures are quoted on.
@MainActor
struct Shape {
    /// Ana at noon on the day timed.
    let ana: Scene
    /// Ana's session start at ``earlierSessions`` sessions on her song.
    let anaEarlier: [Scene]
    /// Sam, who never reviews, at noon on the day timed.
    let sam: Scene
    let concentratedSessions: Int
    let daysHeld: Int
    let daysAtFullSpeed: Int
    let noTempoSessions: Int
    let learnedSongs: Int
    /// Ana's sessions on the day timed, before its noon.
    let practicedToday: Int

    /// How many sessions on her song Ana's earlier starts come after:
    /// three months of daily practice, six, and a year.
    static let earlierSessions = [90, 180, 365]

    init(of folder: URL) throws {
        let journal = try Journal(storage: .folder(folder))
        let people = try journal.people()
        let person = { (name: String) in try #require(people.first { $0.name == name }) }
        let (ana, sam) = (try person(TimingSeed.names[0]), try person(TimingSeed.names[3]))
        let titles = try journal.songTitles()
        let song = { (place: Int) in try #require(titles.first { $0.value == "Song \(place)" }?.key)
        }
        let concentrated = try song(TimingSeed.Place.concentrated)
        let ever = DateInterval(start: .distantPast, end: TimingSeed.now)
        let sessions = try journal.sessions(for: ana, onSong: concentrated, in: ever)
        concentratedSessions = sessions.count
        let held =
            journal.heldTempoLines(of: sessions, inARow: TimingScreens.inARow)
            .songs[concentrated] ?? []
        daysHeld = held.count
        daysAtFullSpeed = held.count { $0.bpm >= 100 }
        noTempoSessions = try journal.sessions(
            for: ana, onSong: try song(TimingSeed.Place.noTempo), in: ever
        ).count
        learnedSongs = try journal.statuses(for: ana).values.count(where: \.canPlay)
        practicedToday = try journal.sessions(
            for: ana, in: DateInterval(start: TimingSeed.timedDay, end: TimingSeed.now)
        ).count
        self.ana = try Scene(ana, on: concentrated, at: TimingSeed.now, in: journal)
        anaEarlier = try Self.earlierSessions.map { count in
            // An hour after that session began: it has ended, and the
            // day's second sitting, if any, hasn't begun.
            let session = try #require(sessions.dropFirst(count - 1).first)
            let moment = session.startedAt.addingTimeInterval(3_600)
            return try Scene(ana, on: concentrated, at: moment, in: journal)
        }
        let samsSong = try #require(try journal.recentSongs(of: sam, before: TimingSeed.now).first)
        self.sam = try Scene(sam, on: samsSong.song, at: TimingSeed.now, in: journal)
    }

    var said: [String] {
        [
            "Ana: \(concentratedSessions) sessions on one song, held on \(daysHeld) days, "
                + "\(daysAtFullSpeed) of them at full speed; \(noTempoSessions) on a song of "
                + "no tempo; \(learnedSongs) songs learned, reviewed in Today's order; "
                + "sessions the morning of the day timed: \(practicedToday).",
            "Sam: \(sam.history.sessions) sessions on his song now, on 6–10 minute plans, "
                + "which review nothing, with songs he could play before the decade began and "
                + "never reviewed.",
            "Ana's earlier starts read her song's history only before their moment; reads "
                + "with no time bound (the scales, the review song's scan) see the whole "
                + "decade, as a household with years of other practice would.",
        ]
    }
}

/// Who a screen reads for, and when, with how much its walks and history
/// reads read.
struct Scene {
    /// The person, by name: each fresh journal finds them by it.
    let person: String
    /// The song chosen on Today, and the session's.
    let song: SongID
    /// The song Today reviews next; nil with none learned.
    let reviewed: SongID?
    let now: Date
    /// The song's history before `now`, which its start reads whole.
    let history: HistoryRows
    /// About how many sessions Today's review walk reads back through.
    let walked: Int

    /// How many sessions a page of the review walk reads
    /// (`Journal.learnedReviewsPage`).
    static let walkPage = 25

    var walkSaid: String { "review walk ≈ \(walked) sessions" }
}

/// What a song's history read reads: its sessions, their steps, and the
/// steps' reps.
struct HistoryRows {
    let sessions: Int
    let steps: Int
    let reps: Int

    var said: String { "song: \(sessions) sessions, \(steps) steps, \(reps) reps" }
}

extension Scene {
    /// `person`'s scene on `song` at `now`, read from `journal`.
    @MainActor
    init(_ person: Person, on song: SongID, at now: Date, in journal: Journal) throws {
        self.person = person.name
        self.song = song
        self.now = now
        let sessions = try journal.sessions(
            for: person, onSong: song, in: DateInterval(start: .distantPast, end: now))
        let steps = sessions.flatMap(\.orderedSteps)
        history = HistoryRows(
            sessions: sessions.count, steps: steps.count,
            reps: steps.reduce(0) { $0 + $1.orderedReps.count })
        let places = try journal.songPlaces(for: person)
        let learnedAt = places.canPlayDates
        let learned = places.statuses.filter(\.value.canPlay).keys
        let since = Dictionary(uniqueKeysWithValues: learned.map { ($0, learnedAt[$0]) })
        reviewed = try Self.reviewedNext(of: person, since: since, on: song, at: now, in: journal)
        walked = try Self.walked(of: person, since: since, at: now, in: journal)
    }

    /// The song Today reviews next in a session on `song`
    /// (`TodayModel.learnedSongs`, `ReviewTarget.inOrder`).
    @MainActor
    private static func reviewedNext(
        of person: Person, since: [SongID: Date?], on song: SongID, at now: Date,
        in journal: Journal
    ) throws -> SongID? {
        let reviews = try journal.wholeReviews(ofSongs: since, for: person, before: now)
        let learned = since.keys.sorted { $0.folderName < $1.folderName }.map {
            ReviewTarget.LearnedSong(
                song: $0, lastReviewed: reviews[$0]?.lastReviewed,
                stoppedInARow: reviews[$0]?.stoppedInARow ?? 0)
        }
        return ReviewTarget.inOrder(learned: learned, recentSongs: [], todaysSong: song)
            .first { $0.kind == .review }?.song
    }

    /// About how many sessions Today's review walk reads, by its stop
    /// rule (`Journal.wholeReviews`): back to the oldest of each learned
    /// song's latest whole review that didn't stop since its learned
    /// date, or that date with none, to the end of a page.
    @MainActor
    private static func walked(
        of person: Person, since: [SongID: Date?], at now: Date, in journal: Journal
    ) throws -> Int {
        guard !since.isEmpty else { return 0 }
        var reach = now
        for (song, learned) in since {
            let runs = try journal.reviewRuns(
                ofSong: song, for: person,
                in: DateInterval(start: learned ?? .distantPast, end: now))
            let settled = runs.last { $0.isWholeReview && $0.ending != .stopped }?.playedAt
            reach = min(reach, settled ?? learned ?? .distantPast)
        }
        // The session holding the run began within the half hour before it.
        let read = try journal.sessions(
            for: person, in: DateInterval(start: reach.addingTimeInterval(-3_600), end: now)
        ).count
        return (read + walkPage - 1) / walkPage * walkPage
    }
}

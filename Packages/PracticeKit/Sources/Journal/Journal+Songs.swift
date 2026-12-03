import Foundation
import SwiftData

extension Journal {
    /// The status of every song `person` has placed, by song path.
    public func statuses(for person: Person) throws -> [String: SongProgress.Status] {
        let personID = person.id
        let all = try context.fetch(FetchDescriptor<SongProgress>()).filter {
            $0.person?.id == personID
        }
        return Dictionary(
            all.map { ($0.songPath, $0.status) }, uniquingKeysWith: { first, _ in first })
    }

    /// When each song `person` has placed reached its status, by song path:
    /// for "Mastered November 20".
    public func statusDates(for person: Person) throws -> [String: Date] {
        let personID = person.id
        let all = try context.fetch(FetchDescriptor<SongProgress>()).filter {
            $0.person?.id == personID
        }
        return Dictionary(
            all.map { ($0.songPath, $0.changedAt) }, uniquingKeysWith: { first, _ in first })
    }

    /// Moves `songPath` to `status` for `person`, keeping when it first
    /// reached Can play.
    public func setStatus(
        _ status: SongProgress.Status, of songPath: String, for person: Person, at date: Date = .now
    ) throws {
        let personID = person.id
        let existing = try context.fetch(
            FetchDescriptor<SongProgress>(predicate: #Predicate { $0.songPath == songPath })
        )
        .first { $0.person?.id == personID }
        if let progress = existing {
            progress.statusValue = status.rawValue
            progress.changedAt = date
            if status.canPlay, progress.canPlaySince == nil { progress.canPlaySince = date }
        } else {
            context.insert(
                SongProgress(person: person, songPath: songPath, status: status, at: date))
        }
        try context.save()
    }

    /// Records `seconds` of `person` playing `songPath` outside a session
    /// ("" for free play on Play, with no song). Returns the record, or nil
    /// for under a second, which is not kept.
    @discardableResult
    public func recordPlay(
        of songPath: String, for person: Person, from start: Date, seconds: Double
    ) throws -> PlayTime? {
        guard seconds >= 1 else { return nil }
        let play = PlayTime(person: person, songPath: songPath, startedAt: start, seconds: seconds)
        context.insert(play)
        try context.save()
        return play
    }

    /// Counts `play` as practice (docs/design.md, *Play*: "Count this as
    /// practice"): its time joins the day's practice, makes the day a
    /// practice day for the streak, and is a song's practice, not its
    /// playing.
    public func countAsPractice(_ play: PlayTime) throws {
        play.countsAsPractice = true
        try context.save()
    }

    /// `person`'s plays in `interval` that they counted as practice.
    func countedPlays(for person: Person, in interval: DateInterval) throws -> [PlayTime] {
        let start = interval.start
        let end = interval.end
        let personID = person.id
        return try context.fetch(
            FetchDescriptor<PlayTime>(
                predicate: #Predicate {
                    $0.countsAsPractice && $0.startedAt >= start && $0.startedAt < end
                },
                sortBy: [SortDescriptor(\.startedAt)])
        ).filter { $0.person?.id == personID }
    }

    /// The time `person` has spent on `songPath`, and how often they came
    /// back to it once they could play it.
    public func time(on songPath: String, for person: Person) throws -> SongTime {
        let personID = person.id
        let sessions = try context.fetch(
            FetchDescriptor<PracticeSession>(
                predicate: #Predicate { $0.songPath == songPath && $0.endedAt != nil })
        ).filter { $0.person?.id == personID }
        let plays = try context.fetch(
            FetchDescriptor<PlayTime>(predicate: #Predicate { $0.songPath == songPath })
        )
        .filter { $0.person?.id == personID }
        let since = try context.fetch(
            FetchDescriptor<SongProgress>(predicate: #Predicate { $0.songPath == songPath })
        )
        .first { $0.person?.id == personID }?.canPlaySince
        let revisits =
            since.map { since in
                sessions.filter { $0.startedAt > since }.count
                    + plays.filter { $0.startedAt > since }.count
            } ?? 0
        let counted = plays.filter(\.countsAsPractice)
        return SongTime(
            practiceSeconds: sessions.compactMap(\.practicedSeconds).reduce(0, +)
                + counted.map(\.seconds).reduce(0, +),
            playingSeconds: plays.filter { !$0.countsAsPractice }.map(\.seconds).reduce(0, +),
            revisits: revisits)
    }
}

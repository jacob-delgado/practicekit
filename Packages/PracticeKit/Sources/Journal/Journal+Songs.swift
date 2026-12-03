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

    /// Records `seconds` of `person` playing `songPath` outside a session.
    public func recordPlay(
        of songPath: String, for person: Person, from start: Date, seconds: Double
    ) throws {
        guard seconds >= 1 else { return }
        context.insert(
            PlayTime(person: person, songPath: songPath, startedAt: start, seconds: seconds))
        try context.save()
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
        return SongTime(
            practiceSeconds: sessions.compactMap(\.practicedSeconds).reduce(0, +),
            playingSeconds: plays.map(\.seconds).reduce(0, +), revisits: revisits)
    }
}

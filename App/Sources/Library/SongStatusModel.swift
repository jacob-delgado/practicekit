import Foundation
import Journal
import Library
import Observation

/// The current person's place with each song: its group, and their time
/// on it. Shared with the player through the environment.
@MainActor
@Observable
final class SongStatusModel {
    private(set) var statuses: [String: SongProgress.Status] = [:]
    /// When each song reached its status.
    private(set) var since: [String: Date] = [:]
    /// The person's time with each song read so far, by its path.
    private(set) var times: [String: SongTime] = [:]
    /// The songs the person spent time with, by path, the latest first, as
    /// last read (``readLastTimes()``).
    private(set) var byLastTime: [String] = []
    /// Whom the songs' groups and times are read for: work for someone
    /// else leaves them as they are.
    private var shown = PersonShown()
    private let journal: Journal?
    private let problems: LibraryProblems

    init(journal: Journal?, problems: LibraryProblems) {
        self.journal = journal
        self.problems = problems
    }

    func refresh(for person: Person?) {
        if person?.id != shown.person?.id {
            times = [:]
            byLastTime = []
        }
        shown.person = person
        guard let journal, let person else {
            statuses = [:]
            since = [:]
            return
        }
        problems.attempt(.notRead("your songs' progress")) { [self] in
            guard shown.shows(person) else { return }
            statuses = try journal.statuses(for: person)
            since = try journal.statusDates(for: person)
        }
    }

    func status(of song: Song) -> SongProgress.Status? {
        statuses[song.relativePath]
    }

    /// "Mastered November 20" (with the year when it isn't this one).
    func reached(_ song: Song, now: Date = .now) -> String? {
        guard let status = status(of: song), let date = since[song.relativePath] else {
            return nil
        }
        let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        let day =
            sameYear
            ? date.formatted(.dateTime.month(.wide).day())
            : date.formatted(.dateTime.month(.wide).day().year())
        return "\(Self.title(status)) \(day)"
    }

    func set(_ status: SongProgress.Status, for song: Song) {
        guard let journal, let person = shown.person else { return }
        let path = song.relativePath
        problems.attempt(.notSaved("\(song.name)'s group", of: path)) { [self] in
            try journal.setStatus(status, of: path, for: person)
            if shown.shows(person) { refresh(for: person) }
        }
    }

    /// Reads the person's time with `song` into ``times``.
    func readTime(on song: Song) {
        guard let journal, let person = shown.person else { return }
        let path = song.relativePath
        problems.attempt(.notRead("your time with this song")) { [self] in
            guard shown.shows(person) else { return }
            times[path] = try journal.time(on: path, for: person)
        }
    }

    /// Reads which songs the person spent time with last into
    /// ``byLastTime``.
    func readLastTimes() {
        guard let journal, let person = shown.person else { return }
        problems.attempt(.notRead("the songs you practiced last")) { [self] in
            guard shown.shows(person) else { return }
            byLastTime = try journal.songsByLastTime(for: person)
        }
    }

    /// Of `songs`, the one the person spent time with last that can play.
    func practicedLast(among songs: [Song]) -> Song? {
        let playable = Dictionary(
            songs.filter(\.isPlayable).map { ($0.relativePath, $0) },
            uniquingKeysWith: { first, _ in first })
        return byLastTime.lazy.compactMap { playable[$0] }.first
    }

    /// What records time just playing `song` outside a session, once it
    /// ends, for the person practicing now: someone chosen meanwhile
    /// doesn't take it, and someone removed meanwhile takes it with them.
    func recorder(forPlaying song: Song) -> (Date, Double) -> Void {
        let player = shown.person?.id
        return { [self] start, seconds in
            recordPlay(of: song, by: player, from: start, seconds: seconds)
        }
    }

    private func recordPlay(of song: Song, by personID: UUID?, from start: Date, seconds: Double) {
        guard let journal, let personID else { return }
        let path = song.relativePath
        problems.attempt(.notSaved("your time just playing")) {
            guard let person = try journal.people().first(where: { $0.id == personID }) else {
                return
            }
            try journal.recordPlay(of: path, for: person, from: start, seconds: seconds)
        }
    }

    /// The sidebar's groups in order, each with its songs; empty groups are
    /// left out, and songs not placed yet come last.
    func groups(of songs: [Song]) -> [(title: String, songs: [Song])] {
        let order: [(String, (SongProgress.Status?) -> Bool)] = [
            ("Working On", { $0 == .workingOn }),
            ("Can Play", { $0?.canPlay == true }),
            ("Want to Learn", { $0 == .wantToLearn }),
            ("Songs", { $0 == nil }),
        ]
        return order.compactMap { title, belongs in
            let members = songs.filter { belongs(status(of: $0)) }
            return members.isEmpty ? nil : (title, members)
        }
    }

    static func title(_ status: SongProgress.Status) -> String {
        switch status {
        case .wantToLearn: "Want to Learn"
        case .workingOn: "Working On"
        case .ableToPlay: "Able to Play"
        case .fullyLearned: "Mastered"
        }
    }
}

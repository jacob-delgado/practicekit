import Foundation
import Journal
import Library
import Observation
import PracticeVocabulary

/// The current person's place with each song: its group, and their time
/// on it. Shared with the player through the environment.
@MainActor
@Observable
final class SongStatusModel {
    private(set) var statuses: [SongID: SongProgress.Status] = [:]
    /// When each song reached its status.
    private(set) var since: [SongID: Date] = [:]
    /// The person's time with each song read so far.
    private(set) var times: [SongID: SongTime] = [:]
    /// The reads of time Try Again has asked for.
    private var timeReadAttempts = 0
    /// How many changes to each song's time since this model began, in
    /// any window, only a read can show: practice on it (a session ended,
    /// a play counted), or a play kept before its time was read here.
    private var timeChanges: [SongID: Int] = [:]
    /// The song that can play the person spent time with last, as last
    /// read (``readPracticedLast(among:)``).
    private(set) var practicedLastID: SongID?
    /// Whose it is, for good: nil while nobody practices.
    let person: Person?
    private let journal: Journal
    private let problems: PersonProblems

    init(for person: Person?, journal: Journal, problems: PersonProblems) {
        self.person = person
        self.journal = journal
        self.problems = problems
    }

    func refresh() {
        guard let person else {
            statuses = [:]
            since = [:]
            return
        }
        problems.attempt(.notRead("your songs' progress")) { [self] in
            let places = try journal.songPlaces(for: person)
            statuses = places.statuses
            since = places.statusDates
        }
    }

    func status(of song: Song) -> SongProgress.Status? {
        statuses[song.id]
    }

    /// "Mastered November 20" (with the year when it isn't this one).
    func reached(_ song: Song, now: Date = .now) -> String? {
        guard let status = status(of: song), let date = since[song.id] else {
            return nil
        }
        let sameYear = Calendar.current.isDate(date, equalTo: now, toGranularity: .year)
        let day =
            sameYear
            ? date.formatted(.dateTime.month(.wide).day())
            : date.formatted(.dateTime.month(.wide).day().year())
        return "\(Self.title(status)) \(day)"
    }

    /// Sets `song`'s status for the person. The journal tells every
    /// window, this one too, whose sidebars group it
    /// (``songStatusChanged``).
    func set(_ status: SongProgress.Status, for song: Song) {
        guard let person else { return }
        let songID = song.id
        problems.attempt(.notSaved("status", ofSong: song.name, subject: songID)) { [self] in
            #if DEBUG
                try UITestJournal.refuseStatusIfAsked()
            #endif
            try journal.setStatus(status, of: songID, for: person)
        }
    }

    /// What the person's time with a song is read again on: the song,
    /// whose time it is, its group, as revisits count from Can Play, and
    /// a change to it only a read can show, from any window. Never on
    /// playing or pausing: a play kept adds to the time held
    /// (``timeChanged(_:)``).
    struct TimeRead: Equatable {
        let song: SongID
        let person: UUID?
        let status: SongProgress.Status?
        let changes: Int
        /// Try Again after a read failed reads again too.
        let attempt: Int
    }

    /// When the person's time with `song` is read again.
    func timeRead(of song: Song) -> TimeRead {
        TimeRead(
            song: song.id, person: person?.id, status: status(of: song),
            changes: timeChanges[song.id] ?? 0, attempt: timeReadAttempts)
    }

    /// Takes `change` to the person's time with its song, whichever
    /// window made it, this one too: a play kept joins the time held, as a
    /// read would count it; practice, or a play kept as the time was still
    /// first read, which that read may have missed, has it read again.
    func timeChanged(_ change: SongTimeChange) {
        guard change.person == person?.id else { return }
        if case .played(let play) = change.change, let held = times[change.song] {
            times[change.song] = held.adding(play)
        } else {
            timeChanges[change.song, default: 0] += 1
        }
    }

    /// Reads the person's time with `song` into ``times``, a slice at a
    /// time: it shows once all of it is read.
    func readTime(on song: Song) async {
        guard let person else { return }
        let songID = song.id
        let problem = LibraryProblems.Problem.notRead("your time with this song")
        let readAgain: @MainActor () -> Void = { [weak self] in self?.timeReadAttempts += 1 }
        await problems.attempt(problem, beginAgain: readAgain) { [self] in
            do {
                times[songID] = try await journal.time(on: songID, for: person)
            } catch is CancellationError {
                // The player closed or moved on, or a removal began: the
                // time shown stays until a read that takes over ends.
            }
        }
    }

    /// Reads which of `songs` that can play the person spent time with
    /// last into ``practicedLastID``.
    func readPracticedLast(among songs: [Song]) {
        guard let person else { return }
        let playable = Set(songs.filter(\.isPlayable).map(\.id))
        problems.attempt(.notRead("the songs you practiced last")) { [self] in
            practicedLastID = try journal.songPracticedLast(for: person, among: playable)
        }
    }

    /// Of `songs`, the one the person spent time with last that can play,
    /// as last read.
    func practicedLast(among songs: [Song]) -> Song? {
        songs.first { $0.id == practicedLastID && $0.isPlayable }
    }

    /// What records time just playing `song` outside a session, once it
    /// ends, for the person practicing now: someone chosen meanwhile
    /// doesn't take it, and someone removed meanwhile takes it with them.
    /// The play kept joins the time held with the song in every window
    /// (``timeChanged(_:)``).
    func recorder(forPlaying song: Song) -> (Date, Double) -> Void {
        let player = person?.id
        return { [self] start, seconds in
            recordPlay(of: song, by: player, from: start, seconds: seconds)
        }
    }

    private func recordPlay(of song: Song, by personID: UUID?, from start: Date, seconds: Double) {
        guard let personID else { return }
        let songID = song.id
        problems.attempt(.notSaved("your time just playing")) { [journal] in
            guard let person = try journal.people().first(where: { $0.id == personID }) else {
                return
            }
            try journal.recordPlay(of: songID, for: person, from: start, seconds: seconds)
        }
    }

    /// The sidebar's groups in order, each with its songs; empty groups are
    /// left out, and songs not placed yet come last. Each is named for the
    /// status the menus set, so a song set Able to Play moves under that
    /// name; Mastered songs go under it too, as a mastered song is one you
    /// can play.
    func groups(of songs: [Song]) -> [(title: String, songs: [Song])] {
        let order: [(String, (SongProgress.Status?) -> Bool)] = [
            ("Working On", { $0 == .workingOn }),
            (Self.title(.ableToPlay), { $0?.canPlay == true }),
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

extension Notification.Name {
    /// A song's status changed in the journal, whatever changed it
    /// (``OpenJournal`` hears it): every window's model reads the
    /// statuses again.
    static let songStatusChanged = Notification.Name("PracticeKitSongStatusChanged")
}

import Foundation
import PracticeVocabulary
import SwiftData

/// Where a person is with one song, and when it got there.
@Model
public final class SongProgress {
    /// The song groups and the two steps of Can play (shown as Able to play
    /// and Mastered).
    public enum Status: String, CaseIterable, Sendable, Comparable {
        case wantToLearn, workingOn, ableToPlay, fullyLearned

        /// Whether the song is in the Can play group.
        public var canPlay: Bool { self == .ableToPlay || self == .fullyLearned }

        /// Earlier in the path from wanting to learn a song to mastering it.
        public static func < (lhs: Status, rhs: Status) -> Bool {
            allCases.firstIndex(of: lhs) ?? 0 < allCases.firstIndex(of: rhs) ?? 0
        }
    }

    /// The identity.
    public internal(set) var id = UUID()
    /// Whose progress it is, one way.
    var person: Person
    /// The song, one way.
    var song: SongRecord
    /// The status, as a ``Status`` raw value.
    var statusValue = Status.wantToLearn.rawValue
    /// When the song first reached Can play, if it has.
    public internal(set) var canPlaySince: Date?
    /// When the song last came into Can play from outside it, which its
    /// reviews count from; nil if it never has. A song in Can play has it.
    public internal(set) var cameIntoCanPlayAt: Date?
    /// When the status last changed.
    public internal(set) var changedAt = Date.now
    /// When the whole song was last reviewed in an ended session, since
    /// it came into Can play; nil if it wasn't. Derived: only
    /// ``apply(_:)`` sets it.
    public private(set) var lastWholeReviewAt: Date?
    /// How many of those latest whole reviews stopped before the end, in
    /// a row. Derived: only ``apply(_:)`` sets it.
    public private(set) var wholeReviewsStoppedInARow = 0

    /// `person`'s progress on `song`.
    init(person: Person, song: SongRecord, status: Status, at date: Date) {
        self.person = person
        self.song = song
        statusValue = status.rawValue
        changedAt = date
        if status.canPlay {
            canPlaySince = date
            cameIntoCanPlayAt = date
        }
    }

    /// The status.
    public var status: Status { Status(rawValue: statusValue) ?? .wantToLearn }

    /// The song.
    public var songID: SongID { song.songID }

    /// Its whole reviews since the song came into Can play, as kept.
    public var reviewFacts: ReviewFacts {
        ReviewFacts(
            lastWholeReviewAt: lastWholeReviewAt, stoppedInARow: wholeReviewsStoppedInARow)
    }

    /// Keeps `facts` as its whole reviews: the one write of its derived
    /// columns, which leaves them be when they're kept already.
    func apply(_ facts: ReviewFacts) {
        guard facts != reviewFacts else { return }
        lastWholeReviewAt = facts.lastWholeReviewAt
        wholeReviewsStoppedInARow = facts.stoppedInARow
    }
}

/// Where a person has placed each song: each one's status and when it
/// reached it, when each they can play came into Can play, and how its
/// whole reviews since went.
public struct SongPlaces: Equatable, Sendable {
    /// The status of every song they placed.
    public let statuses: [SongID: SongProgress.Status]
    /// When each song they placed reached its status: for "Mastered
    /// November 20".
    public let statusDates: [SongID: Date]
    /// When each song they can play came into Can play: from outside it,
    /// the latest time; moved within it, when it first came.
    public let canPlayDates: [SongID: Date]
    /// Each song's whole reviews since it came into Can play, in ended
    /// sessions, as kept.
    public let reviews: [SongID: ReviewFacts]

    /// The places `rows`, one person's, say: a song's first row where
    /// there are more.
    init(_ rows: [SongProgress]) {
        var statuses: [SongID: SongProgress.Status] = [:]
        var statusDates: [SongID: Date] = [:]
        var canPlayDates: [SongID: Date] = [:]
        var reviews: [SongID: ReviewFacts] = [:]
        for row in rows {
            let song = row.songID
            guard statuses[song] == nil else { continue }
            statuses[song] = row.status
            statusDates[song] = row.changedAt
            if row.status.canPlay { canPlayDates[song] = row.cameIntoCanPlayAt }
            reviews[song] = row.reviewFacts
        }
        self.statuses = statuses
        self.statusDates = statusDates
        self.canPlayDates = canPlayDates
        self.reviews = reviews
    }
}

/// Time spent playing a song outside a session: playing, not practice,
/// unless the person counts it.
@Model
public final class PlayTime {
    #Index<PlayTime>([\.person, \.startedAt], [\.person, \.dayValue])

    /// The identity.
    public internal(set) var id = UUID()
    /// Who played, one way.
    var person: Person
    /// The song, one way; nil for free play on Play, with no song.
    var song: SongRecord?
    /// When the playing started.
    public internal(set) var startedAt = Date.now
    /// The day it counts for, as a ``DayNumber`` raw value: the day it
    /// began, in the time zone it began in.
    var dayValue: Int
    /// Seconds played.
    public internal(set) var seconds = 0.0
    /// Whether the person counted it as practice.
    public internal(set) var countsAsPractice = false

    /// `seconds` of `person` playing `song` from `startedAt`, on its day in
    /// `calendar`'s time zone.
    init(
        person: Person, song: SongRecord?, startedAt: Date, seconds: Double,
        in calendar: Calendar
    ) {
        self.person = person
        self.song = song
        self.startedAt = startedAt
        self.seconds = seconds
        dayValue = DayNumber(startedAt, in: calendar).rawValue
    }

    /// The song played; nil for free play.
    public var songID: SongID? { song?.songID }

    /// The day it counts for: the day it began, in the time zone it began
    /// in, wherever it is read after.
    public var day: DayNumber { DayNumber(kept: dayValue) }
}

/// How much time a person has spent on a song, computed from the journal.
public struct SongTime: Equatable, Sendable {
    /// Seconds in sessions on the song.
    public let practiceSeconds: Double
    /// Seconds just playing it.
    public let playingSeconds: Double
    /// Sessions or plays after the song reached Can play.
    public let revisits: Int
    /// When the song first reached Can play, which revisits count from;
    /// nil before it has.
    public let canPlaySince: Date?

    /// The time with `play` added, as a read once `play` is kept would
    /// say: its seconds as playing, and a revisit if it began after the
    /// song reached Can play. A window holding the time adds each play
    /// kept so (``Journal/songTimeChanged``), rather than read it all
    /// again.
    public func adding(_ play: SongPlay) -> SongTime {
        adding(play.spent)
    }

    /// The time with `spent` added, a revisit if it began after the song
    /// reached Can play.
    func adding(_ spent: TimeSpent) -> SongTime {
        SongTime(
            practiceSeconds: practiceSeconds + spent.practice,
            playingSeconds: playingSeconds + spent.playing,
            revisits: revisits + (canPlaySince.map { spent.startedAt > $0 } == true ? 1 : 0),
            canPlaySince: canPlaySince)
    }
}

extension SongTime {
    /// No time yet, revisits counted from `canPlaySince`.
    init(canPlaySince: Date? = nil) {
        self.init(practiceSeconds: 0, playingSeconds: 0, revisits: 0, canPlaySince: canPlaySince)
    }
}

/// A session on a song or a play of it, as its time adds up.
struct TimeSpent: Equatable, Sendable {
    let id: UUID
    let startedAt: Date
    let practice: Double
    let playing: Double

    /// `play`'s time: practice if counted so, else playing.
    init(_ play: PlayTime) {
        id = play.id
        startedAt = play.startedAt
        practice = play.countsAsPractice ? play.seconds : 0
        playing = play.countsAsPractice ? 0 : play.seconds
    }

    /// A session's time, all of it practice.
    init(id: UUID, startedAt: Date, practice: Double) {
        self.id = id
        self.startedAt = startedAt
        self.practice = practice
        playing = 0
    }
}

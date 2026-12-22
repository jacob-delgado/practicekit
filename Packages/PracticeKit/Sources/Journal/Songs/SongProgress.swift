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
    /// When the song last came into Can play from outside it; nil if it
    /// never has.
    public internal(set) var cameIntoCanPlayAt: Date?
    /// When the status last changed.
    public internal(set) var changedAt = Date.now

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
}

/// Time spent playing a song outside a session: playing, not practice,
/// unless the person counts it.
@Model
public final class PlayTime {
    #Index<PlayTime>([\.person, \.startedAt])

    /// The identity.
    public internal(set) var id = UUID()
    /// Who played, one way.
    var person: Person
    /// The song, one way; nil for free play on Play, with no song.
    var song: SongRecord?
    /// When the playing started.
    public internal(set) var startedAt = Date.now
    /// Seconds played.
    public internal(set) var seconds = 0.0
    /// Whether the person counted it as practice.
    public internal(set) var countsAsPractice = false

    /// `seconds` of `person` playing `song` from `startedAt`.
    init(person: Person, song: SongRecord?, startedAt: Date, seconds: Double) {
        self.person = person
        self.song = song
        self.startedAt = startedAt
        self.seconds = seconds
    }

    /// The song played; nil for free play.
    public var songID: SongID? { song?.songID }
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
    /// say: its seconds as practice if counted so, else as playing, and a
    /// revisit if it began after the song reached Can play. A screen
    /// holding the time adds what it keeps so, rather than read it all
    /// again.
    public func adding(_ play: PlayTime) -> SongTime {
        adding(TimeSpent(play))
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
struct TimeSpent {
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

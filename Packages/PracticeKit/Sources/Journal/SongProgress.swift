import Foundation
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
    public var id = UUID()
    /// Whose progress it is.
    public var person: Person?
    /// The song, by its folder relative to the library.
    public var songPath = ""
    /// The status, as a ``Status`` raw value.
    public var statusValue = Status.wantToLearn.rawValue
    /// When the song reached Can play, if it can be played: the last
    /// time it came in from outside the group, as a song moved back to
    /// Working On and learned again starts over.
    public var canPlaySince: Date?
    /// When the status last changed.
    public var changedAt = Date.now

    /// `person`'s progress on `songPath`.
    public init(person: Person, songPath: String, status: Status, at date: Date) {
        self.person = person
        self.songPath = songPath
        statusValue = status.rawValue
        changedAt = date
        if status.canPlay { canPlaySince = date }
    }

    /// The status.
    public var status: Status { Status(rawValue: statusValue) ?? .wantToLearn }
}

/// Time spent playing a song outside a session: playing, not practice,
/// unless the person counts it.
@Model
public final class PlayTime {
    /// The identity.
    public var id = UUID()
    /// Who played.
    public var person: Person?
    /// The song, by its folder relative to the library.
    public var songPath = ""
    /// When the playing started.
    public var startedAt = Date.now
    /// Seconds played.
    public var seconds = 0.0
    /// Whether the person counted it as practice.
    public var countsAsPractice = false

    /// `seconds` of `person` playing `songPath` from `startedAt`.
    public init(person: Person, songPath: String, startedAt: Date, seconds: Double) {
        self.person = person
        self.songPath = songPath
        self.startedAt = startedAt
        self.seconds = seconds
    }
}

/// How much time a person has spent on a song, computed from the journal.
public struct SongTime: Equatable, Sendable {
    /// Seconds in sessions on the song.
    public let practiceSeconds: Double
    /// Seconds just playing it.
    public let playingSeconds: Double
    /// Sessions or plays after the song reached Can play.
    public let revisits: Int
}

import Foundation
import PracticeVocabulary

extension Journal {
    /// Posted on the default notification center once a change to a
    /// person's time with a song is kept, a ``SongTimeChange`` its
    /// object: every window holding that time takes it, whichever window
    /// made it, that one too.
    public static let songTimeChanged = Notification.Name("PracticeKitJournalSongTimeChanged")

    /// Tells of `changes`, each kept (``songTimeChanged``).
    func tellOf(_ changes: [SongTimeChange]) {
        for change in changes {
            NotificationCenter.default.post(name: Self.songTimeChanged, object: change)
        }
    }
}

/// A change to a person's time with a song, kept
/// (``Journal/songTimeChanged``).
public struct SongTimeChange: Equatable, Sendable {
    /// How the time changed.
    public enum Change: Equatable, Sendable {
        /// A play of the song was kept: the time held takes it as a read
        /// now would (``SongTime/adding(_:)``).
        case played(SongPlay)
        /// A session on the song ended, or a play of it was counted as
        /// practice: a read says the time now.
        case practiced
    }

    /// Whose time it is.
    public let person: UUID
    /// The song.
    public let song: SongID
    /// How it changed.
    public let change: Change

    /// `person`'s time with `song`, changed as `change` says.
    public init(person: UUID, song: SongID, change: Change) {
        self.person = person
        self.song = song
        self.change = change
    }
}

/// A play of a song kept, as a person's time with the song counts it.
public struct SongPlay: Equatable, Sendable {
    let spent: TimeSpent
}

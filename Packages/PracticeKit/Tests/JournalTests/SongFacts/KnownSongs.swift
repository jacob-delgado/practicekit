import Foundation
import Journal
import PracticeVocabulary

extension Journal {
    /// A journal kept in memory that knows `songs`, as their imports
    /// leave them, each found at ``KnownSong/tempoBPM``.
    static func inMemory(knowing songs: SongID...) throws -> Journal {
        let journal = try Journal(storage: .inMemory)
        try journal.know(songs)
        return journal
    }

    /// Imports `songs`, as a library's songs are: each begun and finished,
    /// so history may name it.
    func know(_ songs: SongID...) throws {
        try know(songs)
    }

    private func know(_ songs: [SongID]) throws {
        for song in songs {
            try begin(
                FoundSong(
                    id: song, title: "A song", recordingSeconds: 180, stemsID: UUID(),
                    foundTempoBPM: KnownSong.tempoBPM))
            try finish(song)
        }
    }
}

/// What a song the journal knows here was found at, so a run's speed
/// reads as the BPM a test gives it.
enum KnownSong {
    /// The tempo found, in BPM.
    static let tempoBPM = 100.0
}

extension RepTempo {
    /// A song's run read as `bpm` on a song known here
    /// (``KnownSong/tempoBPM``); unmeasured when nil.
    static func song(atBPM bpm: Int?) -> RepTempo {
        bpm.map { .song(speed: Double($0) / KnownSong.tempoBPM) } ?? .unmeasured
    }

    /// `bpm` as `step` keeps it: its share of a song known here on a step
    /// that plays a song, the metronome's on any other; unmeasured when
    /// nil.
    static func played(atBPM bpm: Int?, in step: SessionStep) -> RepTempo {
        guard step.kind.playsSong else { return bpm.map { .metronome(bpm: $0) } ?? .unmeasured }
        return .song(atBPM: bpm)
    }
}

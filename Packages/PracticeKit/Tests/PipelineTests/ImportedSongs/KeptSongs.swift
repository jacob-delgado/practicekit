import Foundation
import Library
import Pipeline
import PracticeVocabulary

/// What the journal keeps of a test's songs, as import reads and writes
/// it: each song importing or ready, with what was found of it, and the
/// calls made in order. A step can be told to fail, as a journal that
/// closed would.
@MainActor
final class KeptSongs: ImportedSongs {
    /// A song as kept.
    struct Kept: Equatable {
        var found: FoundSong
        var isReady: Bool
    }

    /// A step told to fail.
    enum Step: Equatable {
        case begin, finish, abandon, updateFound
    }

    /// Why a step failed: it was told to.
    struct Refused: Error {}

    private(set) var songs: [SongID: Kept] = [:]
    /// The calls made, in order: "begin", "finish", "abandon",
    /// "updateFound".
    private(set) var calls: [String] = []
    /// The steps that fail.
    var failing: Set<Step> = []
    /// Called as a step is taken, before it is kept: to look at the
    /// library as the step finds it.
    var onStep: (Step) -> Void = { _ in }
    /// Awaited as a song is forgotten, before it is: to hold an import as
    /// it settles, the main actor free meanwhile.
    var whileAbandoning: () async -> Void = {}

    nonisolated init() {}

    func facts(of songs: Set<SongID>) -> [SongID: SongFacts] {
        self.songs.filter { songs.contains($0.key) && $0.value.isReady }.mapValues { kept in
            SongFacts(
                title: kept.found.title, artist: kept.found.artist, album: kept.found.album,
                recordingSeconds: kept.found.recordingSeconds,
                recordingTuningSemitones: kept.found.recordingTuningSemitones,
                stemsID: kept.found.stemsID, tempo: SongTempo(foundBPM: kept.found.foundTempoBPM))
        }
    }

    func begin(_ found: FoundSong) throws {
        try take(.begin)
        songs[found.id] = Kept(found: found, isReady: false)
    }

    func finish(_ song: SongID) throws {
        try take(.finish)
        songs[song]?.isReady = true
    }

    func abandon(_ song: SongID) async throws {
        try take(.abandon)
        await whileAbandoning()
        if songs[song]?.isReady == false { songs[song] = nil }
    }

    func updateFound(_ found: FoundSong) throws {
        try take(.updateFound)
        guard let kept = songs[found.id] else { throw Refused() }
        songs[found.id]?.found = FoundSong(
            id: found.id, title: kept.found.title, artist: found.artist ?? kept.found.artist,
            album: found.album ?? kept.found.album, recordingSeconds: found.recordingSeconds,
            recordingTuningSemitones: found.recordingTuningSemitones, stemsID: found.stemsID,
            foundTempoBPM: found.foundTempoBPM)
    }

    /// Renames `song`, as the person does.
    func rename(_ song: SongID, to title: String) {
        guard let kept = songs[song] else { return }
        songs[song]?.found = FoundSong(
            id: song, title: title, artist: kept.found.artist, album: kept.found.album,
            recordingSeconds: kept.found.recordingSeconds,
            recordingTuningSemitones: kept.found.recordingTuningSemitones,
            stemsID: kept.found.stemsID, foundTempoBPM: kept.found.foundTempoBPM)
    }

    /// The facts of every song ready.
    var ready: [SongID: SongFacts] { facts(of: Set(songs.keys)) }

    private func take(_ step: Step) throws {
        calls.append("\(step)")
        onStep(step)
        if failing.contains(step) { throw Refused() }
    }
}

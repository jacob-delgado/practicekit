import Foundation
import PracticeVocabulary
import SwiftData

/// A song of the library, by its ID: what import found of it and the
/// title a person gave it, the same for everyone, which everything a
/// person keeps about the song names one way: their status, their play
/// time, their sessions on it. A record is made by import and never
/// deleted once ready, so a history that names a song always finds it,
/// whether or not its folder is in the library open now.
@Model
final class SongRecord {
    #Index<SongRecord>([\.id])

    /// The song's ID: the name of its folder, `Songs/<id>/`.
    var id = UUID()
    /// Where the song's import is (``State``).
    var stateValue = State.importing.rawValue
    /// When the state last changed: a scan begun before it leaves it be.
    var stateChangedAt = Date.distantPast
    /// When the song was first imported.
    var addedAt = Date.distantPast
    var title = ""
    var artist: String?
    var album: String?
    /// How long the recording plays, measured as it was imported.
    var recordingSeconds = 0.0
    /// How far the recording sits from A440; nil when not measured.
    var recordingTuningSemitones: Double?
    /// Names the folder of the song's tracks, `stems-<stemsID>/`.
    var stemsID = UUID()
    /// The gain those tracks were stored at, set with `stemsID`.
    var stemsGainDB = 0.0
    /// The tempo found in the recording, by import; nil when none was.
    var foundTempoBPM: Double?
    /// The tempo a person confirmed, the song's full speed for everyone;
    /// nil until one does.
    var confirmedTempoBPM: Double?

    /// Where a song's import is: begun, its folder not yet in the library,
    /// or done. Only a ready song is listed, and only one is named by
    /// history.
    enum State: String, CaseIterable {
        case importing
        case ready

        /// The state as the import that began it ends: ready, as it is
        /// once it is.
        func finished() -> State { .ready }

        /// The state as a scan finds the song's folder in the library: an
        /// import cut short after its folder moved in is ready.
        func found() -> State { .ready }
    }

    init(_ found: FoundSong, at date: Date) {
        id = found.id.uuid
        stateChangedAt = date
        addedAt = date
        title = found.title
        artist = found.artist
        album = found.album
        recordingSeconds = found.recordingSeconds
        recordingTuningSemitones = found.recordingTuningSemitones
        stemsID = found.stemsID
        stemsGainDB = found.stemsGainDB
        foundTempoBPM = found.foundTempoBPM
    }

    /// The song's ID, as the library names its folder.
    var songID: SongID { SongID(id) }

    /// The record's state; an unknown value is still importing, never
    /// listed.
    var state: State {
        get { State(rawValue: stateValue) ?? .importing }
        set { stateValue = newValue.rawValue }
    }

    /// The song's tempo: found, and confirmed. Every run on the song keeps
    /// a share of its full speed, read as BPM against it.
    var tempo: SongTempo { SongTempo(foundBPM: foundTempoBPM, confirmedBPM: confirmedTempoBPM) }

    /// The song's facts, as a value.
    var facts: SongFacts {
        SongFacts(
            title: title, artist: artist, album: album, recordingSeconds: recordingSeconds,
            recordingTuningSemitones: recordingTuningSemitones, stemsID: stemsID,
            stemsGainDB: stemsGainDB, tempo: tempo)
    }

    /// Moves the record to `next` at `date`; a state left as it was
    /// keeps its date.
    func change(to next: State, at date: Date) {
        guard next != state else { return }
        state = next
        stateChangedAt = date
    }
}

extension Journal {
    /// The record of `song`, which history names: a song imported and
    /// ready. Throws ``Failure/songUnknown`` for any other, so nothing is
    /// kept of a song the journal can't name. Called inside a write.
    func record(of song: SongID) throws -> SongRecord {
        guard let record = try existingRecord(of: song), record.state == .ready else {
            throw Failure.songUnknown
        }
        return record
    }

    /// The record of `song`, in any state; nil when the journal has none.
    func existingRecord(of song: SongID) throws -> SongRecord? {
        let id = song.uuid
        var descriptor = FetchDescriptor<SongRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}

import Foundation
import PracticeVocabulary
import SwiftData
import Theory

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
    private(set) var stateValue = State.Kind.importing.rawValue
    /// When the state last changed: a scan begun before it leaves it be.
    var stateChangedAt = Date.distantPast
    /// Where the song's folder went in the Trash, while it is there; nil
    /// in every other state. Only ``state`` sets it, with the state.
    private(set) var trashedPath: String?
    /// When the song was first imported.
    var addedAt = Date.distantPast
    var title = ""
    var artist: String?
    var album: String?
    /// How long the recording plays, measured as it was imported.
    var recordingSeconds = 0.0
    /// How far the recording sits from A440; nil when not measured.
    var recordingTuningSemitones: Double?
    /// Names the folder of the song's tracks, `stems-<stemsID>/`, whose
    /// files keep the gain they were stored at.
    var stemsID = UUID()
    /// The tempo found in the recording as it was imported, or, where
    /// import found none and no one gave one, from the beats the player
    /// finds as the song first opens; nil when neither found one.
    var foundTempoBPM: Double?
    /// The tempo a person confirmed, the song's full speed for everyone;
    /// nil until one does.
    var confirmedTempoBPM: Double?
    /// The home of the key heard in the song's sound, 0 for C to 11 for
    /// B, kept with its mode's raw value; nil until it was heard.
    var heardKeyHome: Int?
    var heardKeyModeValue: String?
    /// The home and mode of the key a person chose; nil until one did.
    var chosenKeyHome: Int?
    var chosenKeyModeValue: String?
    /// The band's guitar tuning, by its raw value, as a person said;
    /// standard until one does.
    var guitarTuningValue = GuitarTuning.standard.rawValue
    /// The fret of the band's capo, as a person said; 0 for none.
    var recordedCapo = 0
    /// When sections were first found in its sound, none found included;
    /// nil until then. The song opening looks for them only while nil,
    /// so a person who removed every one keeps none.
    var sectionsFoundAt: Date?
    /// When Find Chords last kept the chords found in its sound, none
    /// found included; nil until it first did.
    var chordsFoundAt: Date?
    /// When a person last changed its chords in time; nil until one did,
    /// and again once chords found replace theirs. While set, finding the
    /// chords again asks first.
    var chordsCorrectedAt: Date?
    /// When a person last removed its lyrics, which no lookup brings back
    /// unasked; nil while it has lyrics, or none were ever removed.
    var lyricsRemovedAt: Date?
    /// When a lookup last found no cover art for it; nil until one did.
    var coverArtNotFoundAt: Date?
    /// The song's tab, by the identity that names its file,
    /// `tab-<tabID>.<ext>`, with where its bar 1 starts and the song's
    /// beats to each of its quarter notes: all three, or none with no tab.
    var tabID: UUID?
    var tabStartSeconds: Double?
    var tabBeatsPerQuarter: Double?
    /// The song's bar: beats in it, at least 1, and how many clicks
    /// after the first played the accent falls, from 0.
    var beatsPerBar = 4
    var accentOffset = 0
    /// Its sections, retired ones too.
    @Relationship(deleteRule: .cascade, inverse: \SectionRecord.song)
    var sections: [SectionRecord]? = []
    /// Its progression, in no order: `position` orders it.
    @Relationship(deleteRule: .cascade, inverse: \SongChord.song)
    var chords: [SongChord]? = []
    /// Its chords in time, in no order: `timeSeconds` orders them.
    @Relationship(deleteRule: .cascade, inverse: \TimelineChord.song)
    var timeline: [TimelineChord]? = []
    /// Its lyrics, in no order: `position` orders them.
    @Relationship(deleteRule: .cascade, inverse: \LyricLine.song)
    var lyricLines: [LyricLine]? = []

    /// Where a song is: its import begun, its folder not yet in the
    /// library; ready; or in the Trash, its folder moved there, to the
    /// folder it carries. Only a ready song is listed, and only one is
    /// named by new history.
    enum State: Equatable {
        case importing
        case ready
        case inTrash(at: URL)

        /// A state as the journal keeps it, without its data: the raw
        /// value of `stateValue`.
        enum Kind: String, CaseIterable {
            case importing
            case ready
            case inTrash
        }

        /// The state as the journal keeps it.
        var kind: Kind {
            switch self {
            case .importing: .importing
            case .ready: .ready
            case .inTrash: .inTrash
            }
        }

        /// The state as the import that began it ends: ready, as it is
        /// once it is; a song in the Trash is left there, for a scan that
        /// finds its folder to find it ready.
        func finished() -> State {
            if case .inTrash = self { self } else { .ready }
        }

        /// The state as a scan finds the song's folder in the library: an
        /// import cut short after its folder moved in is ready, and so is
        /// a song whose folder was dragged back from the Trash.
        func found() -> State { .ready }

        /// The state once the song's folder goes to the Trash, to
        /// `folder`: only a ready song's does, as only one is listed.
        func trashed(to folder: URL) throws(Journal.Failure) -> State {
            guard self == .ready else { throw .songUnknown }
            return .inTrash(at: folder)
        }

        /// The state once the song's folder is put back from the Trash.
        func putBack() throws(Journal.Failure) -> State {
            guard case .inTrash = self else { throw .songNotInTrash }
            return .ready
        }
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
        foundTempoBPM = found.foundTempoBPM
    }

    /// The song's ID, as the library names its folder.
    var songID: SongID { SongID(id) }

    /// The record's state, kept as its kind and, in the Trash, where its
    /// folder went; an unknown value, or the Trash without a folder, is
    /// still importing, never listed.
    var state: State {
        get {
            switch State.Kind(rawValue: stateValue) {
            case .ready: .ready
            case .inTrash:
                trashedPath.map { .inTrash(at: URL(filePath: $0, directoryHint: .isDirectory)) }
                    ?? .importing
            case .importing, nil: .importing
            }
        }
        set {
            stateValue = newValue.kind.rawValue
            if case .inTrash(let folder) = newValue {
                trashedPath = folder.path(percentEncoded: false)
            } else {
                trashedPath = nil
            }
        }
    }

    /// The song's tempo: found, and confirmed. Every run on the song keeps
    /// a share of its full speed, read as BPM against it.
    var tempo: SongTempo { SongTempo(foundBPM: foundTempoBPM, confirmedBPM: confirmedTempoBPM) }

    /// The song's key: heard in its sound, and chosen by a person.
    var key: SongKey {
        get {
            SongKey(
                heard: Self.scale(home: heardKeyHome, mode: heardKeyModeValue),
                chosen: Self.scale(home: chosenKeyHome, mode: chosenKeyModeValue))
        }
        set {
            (heardKeyHome, heardKeyModeValue) = Self.kept(newValue.heard)
            (chosenKeyHome, chosenKeyModeValue) = Self.kept(newValue.chosen)
        }
    }

    /// How the song was recorded, as a person said: standard for a
    /// tuning this build doesn't know, as the face rule never lets one
    /// be written.
    var tuning: SongTuning {
        get {
            SongTuning(
                tuning: GuitarTuning(rawValue: guitarTuningValue) ?? .standard,
                recordedCapo: recordedCapo)
        }
        set {
            guitarTuningValue = newValue.tuning.rawValue
            recordedCapo = newValue.recordedCapo
        }
    }

    /// The song's tab: nil unless all three of its columns are kept, as
    /// the journal writes them.
    var tab: AdoptedTab? {
        get {
            guard let tabID, let tabStartSeconds, let tabBeatsPerQuarter else { return nil }
            return AdoptedTab(
                id: tabID, startSeconds: tabStartSeconds, beatsPerQuarter: tabBeatsPerQuarter)
        }
        set {
            tabID = newValue?.id
            tabStartSeconds = newValue?.startSeconds
            tabBeatsPerQuarter = newValue?.beatsPerQuarter
        }
    }

    /// The scale kept as `home` and `mode`; nil unless both are, as the
    /// journal writes them.
    private static func scale(home: Int?, mode: String?) -> ModalScale? {
        guard let home, let mode = mode.flatMap(Mode.init(rawValue:)) else { return nil }
        return ModalScale(home: PitchClass(home), mode: mode)
    }

    /// `scale` as its columns keep it.
    private static func kept(_ scale: ModalScale?) -> (home: Int?, mode: String?) {
        (scale?.home.value, scale?.mode.rawValue)
    }

    /// The song's bar, as its click counts it: one a click can play, as
    /// the player's reads it. A bar of no beats is four accented on the
    /// first, and an accent before the first click is on it; one moved
    /// past a shorter bar stays, for the longer bar to get it back.
    var bar: SongBar {
        get { SongBar(beats: beatsPerBar, accentOffset: accentOffset) }
        set {
            guard newValue.beats >= 1 else {
                (beatsPerBar, accentOffset) = (SongBar().beats, SongBar().accentOffset)
                return
            }
            (beatsPerBar, accentOffset) = (newValue.beats, max(newValue.accentOffset, 0))
        }
    }

    /// The song's facts, as a value.
    var facts: SongFacts {
        SongFacts(
            title: title, artist: artist, album: album, recordingSeconds: recordingSeconds,
            recordingTuningSemitones: recordingTuningSemitones, stemsID: stemsID,
            tempo: tempo, key: key, tuning: tuning, tab: tab, bar: bar)
    }

    /// Where its chords in time came from, as its two dates say: found,
    /// found and then corrected, or added by a person and never found;
    /// nil while neither date is set, as no chords were ever kept
    /// (`face SongRecord.chords`).
    var chordsSource: ChordTimeline.Source? {
        switch (chordsFoundAt, chordsCorrectedAt) {
        case (nil, nil): nil
        case (_?, nil): .found
        case (_?, _?): .corrected
        case (nil, _?): .added
        }
    }

    /// Moves the record to `next` at `date`; a state left as it was
    /// keeps its date. Leaving the Trash forgets where its folder was
    /// there, as the state carries it.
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

    /// The records of those of `songs` the journal has, in any state.
    func records(of songs: Set<SongID>) throws -> [PersistentIdentifier] {
        let ids = songs.map(\.uuid)
        return try context.fetchIdentifiers(
            FetchDescriptor<SongRecord>(predicate: #Predicate { ids.contains($0.id) }))
    }
}

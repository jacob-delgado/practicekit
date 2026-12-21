import Foundation

/// What the journal keeps of a song, the same for everyone who practices
/// it: what import found in its recording, and the title a person gave
/// it. The library's folder holds only audio; these are joined to it by
/// the song's ``SongID``.
public struct SongFacts: Equatable, Sendable {
    /// The song's title: its file's title tag, or else the file's name,
    /// until a person renames it.
    public var title: String
    /// The artist tag.
    public var artist: String?
    /// The album tag.
    public var album: String?
    /// How long the recording plays, measured as it was imported: which
    /// recording the song is once its separated tracks are deleted.
    public var recordingSeconds: Double
    /// How far the recording sits from A440, in semitones, positive
    /// sharp; nil when it wasn't measured.
    public var recordingTuningSemitones: Double?
    /// Names the folder of the song's separated tracks, `stems-<id>/`.
    public var stemsID: UUID
    /// The gain, in decibels, the tracks `stemsID` names were stored at:
    /// 24-bit FLAC can't hold a separated stem's peaks above full scale,
    /// so the four were scaled down together, and playback undoes it.
    public var stemsGainDB: Double
    /// The song's tempo: found in the recording, and confirmed by a
    /// person.
    public var tempo: SongTempo
    /// The song's key: heard in its sound, and chosen by a person.
    public var key: SongKey
    /// How the song was recorded: the band's guitar tuning and capo, as a
    /// person said.
    public var tuning: SongTuning
    /// The song's tab, and how it lies over the recording; nil with none.
    public var tab: AdoptedTab?

    /// A song's facts, as given.
    public init(
        title: String, artist: String? = nil, album: String? = nil, recordingSeconds: Double,
        recordingTuningSemitones: Double? = nil, stemsID: UUID, stemsGainDB: Double = 0,
        tempo: SongTempo = SongTempo(), key: SongKey = SongKey(),
        tuning: SongTuning = SongTuning(), tab: AdoptedTab? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.recordingSeconds = recordingSeconds
        self.recordingTuningSemitones = recordingTuningSemitones
        self.stemsID = stemsID
        self.stemsGainDB = stemsGainDB
        self.tempo = tempo
        self.key = key
        self.tuning = tuning
        self.tab = tab
    }
}

/// What an import found of a song, for the journal to keep: its new
/// tracks, and what was read and measured of the file they came from.
public struct FoundSong: Equatable, Sendable {
    /// The song imported.
    public var id: SongID
    /// The title a new song is given: its file's title tag, or else the
    /// file's name. A song imported again keeps the title it has.
    public var title: String
    /// The artist tag; nil keeps the one a song imported again has.
    public var artist: String?
    /// The album tag; nil keeps the one a song imported again has.
    public var album: String?
    /// How long the recording plays.
    public var recordingSeconds: Double
    /// How far the recording sits from A440, in semitones; nil when it
    /// couldn't be measured.
    public var recordingTuningSemitones: Double?
    /// The folder of the new tracks, `stems-<id>/`.
    public var stemsID: UUID
    /// The gain, in decibels, those tracks were stored at.
    public var stemsGainDB: Double
    /// The tempo found in the recording, in BPM; nil when none was.
    public var foundTempoBPM: Double?

    /// What an import found, as given.
    public init(
        id: SongID, title: String, artist: String? = nil, album: String? = nil,
        recordingSeconds: Double, recordingTuningSemitones: Double? = nil, stemsID: UUID,
        stemsGainDB: Double = 0, foundTempoBPM: Double? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.recordingSeconds = recordingSeconds
        self.recordingTuningSemitones = recordingTuningSemitones
        self.stemsID = stemsID
        self.stemsGainDB = stemsGainDB
        self.foundTempoBPM = foundTempoBPM
    }

    /// The song `id` found as `facts` say: an import of it again, or a
    /// sample song kept as an import would keep it.
    public init(id: SongID, facts: SongFacts) {
        self.init(
            id: id, title: facts.title, artist: facts.artist, album: facts.album,
            recordingSeconds: facts.recordingSeconds,
            recordingTuningSemitones: facts.recordingTuningSemitones, stemsID: facts.stemsID,
            stemsGainDB: facts.stemsGainDB, foundTempoBPM: facts.tempo.foundBPM)
    }
}

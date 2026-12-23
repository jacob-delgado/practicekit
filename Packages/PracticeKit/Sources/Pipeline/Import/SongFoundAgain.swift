import Accelerate
import Analysis
import Audio
import Foundation
import Library
import PracticeVocabulary

/// What Add Again finds of a song in the library the journal has no
/// record of, as after a fresh start: its newest whole tracks, measured,
/// their tempo and tuning heard again, and its name from its mixes. The
/// gain they were stored at is in their own tags, which a scan reads
/// (``StemFiles/storedGain``), so the song plays as loud as before. Tracks
/// written before PracticeKit kept it there keep none: the four keep
/// their balance, and the song plays as much quieter as its headroom
/// was, until its file is imported again.
public enum SongFoundAgain {
    /// Why a song's folder can't be added again.
    public enum Failure: Error, Equatable {
        /// It holds no whole set of tracks.
        case noTracks
    }

    /// The song in `folder`, as Add Again lists it, read away from the
    /// caller's actor: its four tracks are read whole to hear them again.
    /// Throws ``Failure/noTracks`` for a folder without whole tracks, and
    /// what reading them throws when they can't be read.
    @concurrent
    public static func found(in folder: SongFolderFound) async throws -> FoundSong {
        guard let (stemsID, stems) = newest(folder.completeStems) else {
            throw Failure.noTracks
        }
        let named = await name(fromMixesIn: SongFolder.mixes(in: folder.folder))
        let seconds = try AudioFile.durationSeconds(of: stems.url(for: .drums))
        let mix = try mixed(stems)
        try Task.checkCancellation()
        return FoundSong(
            id: folder.id, title: named.title ?? untitled(lasting: seconds), artist: named.artist,
            album: named.album, recordingSeconds: seconds,
            recordingTuningSemitones: Tuning.offset(of: mix)?.value, stemsID: stemsID,
            foundTempoBPM: Tempo.estimate(of: mix))
    }

    /// What a song no mix names is called: untitled, and its length,
    /// "A song without a name (4:12)", so the songs Add Again finds with
    /// no name can be told apart before they're renamed.
    private static func untitled(lasting seconds: Double) -> String {
        let length = Duration.seconds(Int(seconds.rounded(.down)))
            .formatted(.time(pattern: .minuteSecond))
        return "\(Song.untitled) (\(length))"
    }

    /// The newest of `stems`, whole sets of tracks by the ID each one's
    /// folder is named for, by when each folder was made: tracks made
    /// again replace the old only once whole, so the newest whole are the
    /// ones that played.
    private static func newest(_ stems: [UUID: StemFiles]) -> (UUID, StemFiles)? {
        stems.max { made($0.value.folder) < made($1.value.folder) }.map { ($0.key, $0.value) }
    }

    /// When `folder` was made; long ago when that can't be read.
    private static func made(_ folder: URL) -> Date {
        do {
            return try folder.resourceValues(forKeys: [.creationDateKey]).creationDate
                ?? .distantPast
        } catch {
            // Unread, it is taken as the oldest: whole tracks that can say
            // when they were made are the likelier ones that played.
            return .distantPast
        }
    }

    /// The song's name, as its mixes in `mixes` give it: the title of the
    /// newest one whose title can be read, by its tags if export tagged
    /// it, else by its file's name, so a song renamed since its last
    /// tagged export comes back under its new title, but as the newest
    /// tagged one holds it where its file's name is that title made safe
    /// for a file ("AC-DC- Thunderstruck" for "AC/DC: Thunderstruck");
    /// the artist and album of the newest tagged one, whatever its title,
    /// as a song's mixes folder holds only its own mixes; none when no
    /// mix says.
    private static func name(fromMixesIn mixes: URL) async -> SongTags {
        var title: String?
        var namedBy: String?
        for file in newestFirst(mixesIn: mixes) {
            let tags = await exportTags(of: file)
            if title == nil, tags == nil {
                title = MixFileName.songTitle(ofFileName: file.lastPathComponent)
                namedBy = title.map { _ in file.lastPathComponent }
            }
            guard let tags else { continue }
            if let tagged = tags.title,
                title == nil || namedBy.map({ MixFileName.name($0, isMadeFor: tagged) }) == true
            {
                title = tagged
            }
            return SongTags(title: title, artist: tags.artist, album: tags.album)
        }
        return SongTags(title: title)
    }

    /// The title, artist and album export tagged `mix` with, less what it
    /// added; nil for a mix export doesn't tag, or one whose title tag
    /// isn't export's.
    private static func exportTags(of mix: URL) async -> SongTags? {
        guard taggedExtensions.contains(mix.pathExtension.lowercased()) else { return nil }
        let tags = await SongTags.read(from: mix)
        guard let title = tags.title.flatMap(ExportVariant.songTitle(ofTitleTag:)) else {
            return nil
        }
        return SongTags(
            title: title, artist: tags.artist,
            album: tags.album.flatMap(ExportVariant.album(ofTag:)))
    }

    /// The extensions of the mixes export tags: an M4A's and an MP3's.
    private static let taggedExtensions = Set(
        [AudioFileFormat.aac, .mp3].map(\.fileExtension))

    /// The mixes in `mixes`, the newest first; none when it can't be read.
    private static func newestFirst(mixesIn mixes: URL) -> [URL] {
        let extensions = Set(AudioFileFormat.allCases.map(\.fileExtension))
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: mixes, includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles])
        } catch {
            // No mixes, or none that can be read: the song has no name.
            return []
        }
        return files.filter { extensions.contains($0.pathExtension.lowercased()) }
            .map { ($0, modified($0)) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    /// When `file` was last changed; long ago when that can't be read.
    private static func modified(_ file: URL) -> Date {
        do {
            return try file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate ?? .distantPast
        } catch {
            // Unread, it is taken as the oldest, so it names the song last.
            return .distantPast
        }
    }

    /// The four tracks of `stems` summed into one channel, as the song
    /// sounded, to hear its tempo and tuning in.
    private static func mixed(_ stems: StemFiles) throws -> AudioSamples {
        var mono: [Float] = []
        var sampleRate = 44_100.0
        for stem in Stem.allCases {
            try Task.checkCancellation()
            let audio = try AudioFile.load(stems.url(for: stem))
            sampleRate = audio.sampleRate
            if audio.frameCount > mono.count {
                mono += [Float](repeating: 0, count: audio.frameCount - mono.count)
            }
            let share = 1 / Float(max(audio.channels.count, 1))
            for channel in audio.channels {
                let count = channel.count
                let sum = vDSP.add(mono[..<count], vDSP.multiply(share, channel))
                mono.replaceSubrange(..<count, with: sum)
            }
        }
        return AudioSamples(channels: [mono], sampleRate: sampleRate)
    }
}

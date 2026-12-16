import AVFoundation
import Foundation
import Library
import PracticeVocabulary

/// Where a song from a file goes in the library: the song of the library
/// it already is, by its title and its recording's length, or a new one.
enum SongPlace: Equatable {
    /// The file's song, already in the library: the queue leaves it be,
    /// and Import Again asks before redoing it.
    case imported(SongID)
    /// The file's song, its tracks deleted, known by its title and its
    /// recording's length: imported into again without asking.
    case withoutTracks(SongID)
    /// No song of the library's: a new one, titled `title`.
    case new(title: String)

    /// The song's ID; nil for a new song, which has none yet.
    var song: SongID? {
        switch self {
        case .imported(let id), .withoutTracks(let id): id
        case .new: nil
        }
    }

    /// Songs this much apart in length are different songs of one title.
    private static let sameLengthSeconds = 0.5

    /// The title a song from `file` is given: its title tag, or else its
    /// file's name.
    static func title(of file: URL) -> String {
        SongTags.title(of: file) ?? file.deletingPathExtension().lastPathComponent
    }

    /// How long the audio in `file` plays; nil when it can't be read.
    static func seconds(of file: URL) -> Double? {
        let audio: AVAudioFile
        do {
            audio = try AVAudioFile(forReading: file)
        } catch {
            return nil
        }
        return Double(audio.length) / audio.fileFormat.sampleRate
    }

    /// Where the song from `file`, `seconds` long, goes among `songs`,
    /// the library's: the song with its title, or that title numbered
    /// beside another ("Name 2"), whose recording is as long, one with
    /// tracks first; else a new song, titled as the file, numbered when
    /// another song has the title. A file that can't be measured is no
    /// song's.
    init(of file: URL, seconds: Double?, among songs: [LibrarySong]) {
        let title = Self.title(of: file)
        let titled = songs.compactMap { song in
            Self.number(of: song.title, titled: title).map { (song: song, number: $0) }
        }
        .sorted { $0.number < $1.number }.map(\.song)
        if let seconds, let found = Self.song(as: seconds, among: titled) {
            self = found
            return
        }
        let taken = Set(titled.map(\.title))
        let free = (1...).lazy.map { $0 == 1 ? title : "\(title) \($0)" }.first {
            !taken.contains($0)
        }
        self = .new(title: free ?? title)
    }

    /// Where the song from `file`, `seconds` long, goes as its import
    /// ends, among `songs`: this place, as the import began, unless it was
    /// a new song and another window's import has since saved the file's
    /// song; then that song.
    func atSave(of file: URL, seconds: Double?, among songs: [LibrarySong]) -> SongPlace {
        guard case .new = self else { return self }
        return SongPlace(of: file, seconds: seconds, among: songs)
    }

    /// The song among `titled` whose recording is `seconds` long: one with
    /// tracks first, else one without.
    private static func song(as seconds: Double, among titled: [LibrarySong]) -> SongPlace? {
        let asLong = titled.filter { abs($0.recordingSeconds - seconds) < sameLengthSeconds }
        if let song = asLong.first(where: \.hasTracks) { return .imported(song.id) }
        return asLong.first.map { .withoutTracks($0.id) }
    }

    /// 1 when `songTitle` is `title`, N when it is "`title` N" for N of 2
    /// or more; nil otherwise.
    private static func number(of songTitle: String, titled title: String) -> Int? {
        if songTitle == title { return 1 }
        guard songTitle.hasPrefix(title + " "),
            let number = Int(songTitle.dropFirst(title.count + 1)), number >= 2,
            songTitle == "\(title) \(number)"
        else { return nil }
        return number
    }
}

/// A song of the library as import asks after it: what the journal knows
/// of it, and whether its folder holds the tracks it names.
struct LibrarySong: Equatable, Sendable {
    let id: SongID
    let folder: URL
    let title: String
    let recordingSeconds: Double
    let hasTracks: Bool

    /// The songs of `library`: those of its folders the journal knows,
    /// as `songs` says. A library that can't be read has none, so a file
    /// is a new song.
    @MainActor
    static func songs(
        of library: LibraryLocation, known songs: any ImportedSongs
    ) throws
        -> [LibrarySong]
    {
        let folders: [(id: SongID, folder: URL)]
        do {
            folders = try SongFolder.songFolders(in: library)
        } catch {
            // Unread, no song is known to be the file's: it is a new one.
            return []
        }
        let facts = try songs.facts(of: Set(folders.map(\.id)))
        return folders.compactMap { found in
            facts[found.id].map { facts in
                LibrarySong(
                    id: found.id, folder: found.folder, title: facts.title,
                    recordingSeconds: facts.recordingSeconds,
                    hasTracks: StemFiles.isComplete(
                        SongFolder.stems(facts.stemsID, in: found.folder)))
            }
        }
    }
}

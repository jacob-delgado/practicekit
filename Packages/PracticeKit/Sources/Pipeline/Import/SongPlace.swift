import AVFoundation
import Foundation
import Library
import PracticeVocabulary

/// Where a song from a file goes in the library: the song of the library
/// it already is, by its title and its length, or a new one.
enum SongPlace: Equatable {
    /// The file's song, already in the library: the queue leaves it be,
    /// and Import Again asks before redoing it.
    case imported(SongID)
    /// The file's song, its tracks deleted, known by its title and the
    /// length it keeps: imported into again without asking.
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

    /// Where the song from `file` goes in `library`: the song with its
    /// title, or that title numbered beside another ("Name 2"), that is as
    /// long, by its tracks or, those deleted or damaged, by the length its
    /// info keeps; else a new song, titled as the file, numbered when
    /// another song has the title. A file that can't be measured is no
    /// song's.
    init(of file: URL, in library: LibraryLocation) {
        let title = Self.title(of: file)
        let titled = Self.songs(titled: title, in: library)
        if let seconds = Self.seconds(of: file), let found = Self.song(as: seconds, among: titled) {
            self = found
            return
        }
        let taken = Set(titled.compactMap(\.info.title))
        let free = (1...).lazy.map { $0 == 1 ? title : "\(title) \($0)" }.first {
            !taken.contains($0)
        }
        self = .new(title: free ?? title)
    }

    /// Where the song from `file` goes as its import ends: this place, as
    /// the import began, unless it was a new song and another window's
    /// import has since saved the file's song; then that song.
    func atSave(of file: URL, in library: LibraryLocation) -> SongPlace {
        guard case .new = self else { return self }
        return SongPlace(of: file, in: library)
    }

    /// The song among `titled` that is `seconds` long: one with tracks
    /// first, measured by them, else one without, by the length it keeps.
    private static func song(as seconds: Double, among titled: [TitledSong]) -> SongPlace? {
        var withoutTracks: SongID?
        for song in titled {
            guard let stems = StemFiles.newest(among: SongFolder.stemsFolders(in: song.folder))
            else {
                if isAsLong(song.info.durationSeconds, as: seconds) {
                    withoutTracks = withoutTracks ?? song.id
                }
                continue
            }
            let held = Self.seconds(of: stems.url(for: .drums)) ?? song.info.durationSeconds
            if isAsLong(held, as: seconds) { return .imported(song.id) }
        }
        return withoutTracks.map(SongPlace.withoutTracks)
    }

    /// The songs in `library` titled `title`, or numbered beside it
    /// ("Name 2"), the title itself first, then by number. A library that
    /// can't be read has none.
    private static func songs(titled title: String, in library: LibraryLocation) -> [TitledSong] {
        let folders: [(id: SongID, folder: URL)]
        do {
            folders = try SongFolder.songFolders(in: library)
        } catch {
            // Unread, no song is known to be the file's: it is a new one.
            return []
        }
        return folders.compactMap { song in
            let info = SongInfo.load(from: SongInfo.url(in: song.folder))
            guard let number = number(of: info.title, titled: title) else { return nil }
            return TitledSong(id: song.id, folder: song.folder, info: info, number: number)
        }
        .sorted { $0.number < $1.number }
    }

    /// A song of the library titled as a file's song, or numbered beside
    /// it: `number` 1 for the title itself.
    private struct TitledSong {
        let id: SongID
        let folder: URL
        let info: SongInfo
        let number: Int
    }

    /// 1 when `songTitle` is `title`, N when it is "`title` N" for N of 2
    /// or more; nil otherwise.
    private static func number(of songTitle: String?, titled title: String) -> Int? {
        guard let songTitle else { return nil }
        if songTitle == title { return 1 }
        guard songTitle.hasPrefix(title + " "),
            let number = Int(songTitle.dropFirst(title.count + 1)), number >= 2,
            songTitle == "\(title) \(number)"
        else { return nil }
        return number
    }

    /// Whether `held`, a song's length, is a file `seconds` long's.
    private static func isAsLong(_ held: Double?, as seconds: Double) -> Bool {
        guard let held else { return false }
        return abs(held - seconds) < sameLengthSeconds
    }
}

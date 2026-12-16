import Audio
import Foundation
import PracticeVocabulary

/// A song's complete set of stem files.
///
/// FLAC stems are 24-bit, and 24-bit cannot hold the peaks above full scale a
/// separated stem can have, so the stems were scaled down together before
/// storing and `headroom.json` records by how much. Playback undoes
/// ``storedGain`` to restore the separation exactly.
public struct StemFiles: Equatable, Sendable {
    private let drums: URL
    private let bass: URL
    private let other: URL
    private let vocals: URL

    /// The gain applied to every stem when it was stored (0 dB for WAV).
    public let storedGain: Decibels

    /// The four stems' files, stored scaled by `storedGain`, taken as
    /// given: nothing is read or checked. ``find(in:)`` finds them in a
    /// song's `stems` folder instead.
    public init(drums: URL, bass: URL, other: URL, vocals: URL, storedGain: Decibels) {
        self.drums = drums
        self.bass = bass
        self.other = other
        self.vocals = vocals
        self.storedGain = storedGain
    }

    /// The file holding one stem.
    public func url(for stem: Stem) -> URL {
        switch stem {
        case .drums: drums
        case .bass: bass
        case .other: other
        case .vocals: vocals
        }
    }

    /// The folder the four files are in.
    public var folder: URL { drums.deletingLastPathComponent() }

    /// The newest complete set of stems among `folders`, a song's folders
    /// of tracks: the one made last, should a set made again be found
    /// beside the one it replaced. None when no folder holds all four.
    public static func newest(
        among folders: [URL], fileManager: FileManager = .default
    )
        -> StemFiles?
    {
        folders.sorted { created($0) > created($1) }.lazy
            .compactMap { find(in: $0, fileManager: fileManager) }.first
    }

    /// When `folder` was made; long ago when that can't be read.
    private static func created(_ folder: URL) -> Date {
        do {
            return try folder.resourceValues(forKeys: [.creationDateKey]).creationDate
                ?? .distantPast
        } catch {
            // Unknown: counted oldest, so a folder dated is preferred.
            return .distantPast
        }
    }

    /// The complete stem set in a folder of tracks: FLAC if all four exist,
    /// otherwise WAV if all four exist, otherwise none.
    public static func find(in folder: URL, fileManager: FileManager = .default) -> StemFiles? {
        for format in ["flac", "wav"] {
            func file(_ stem: Stem) -> URL { folder.appending(path: "\(stem.rawValue).\(format)") }
            let complete = Stem.allCases.allSatisfy {
                fileManager.fileExists(atPath: file($0).path(percentEncoded: false))
            }
            if complete {
                return StemFiles(
                    drums: file(.drums), bass: file(.bass), other: file(.other),
                    vocals: file(.vocals),
                    storedGain: format == "flac" ? storedGain(in: folder) : Decibels(0))
            }
        }
        return nil
    }

    private struct Headroom: Decodable {
        let gainDB: Double

        enum CodingKeys: String, CodingKey { case gainDB = "gain_db" }
    }

    /// The gain the stems were written at. A file that can't be read counts
    /// as none, for the library's list: the stems play as written.
    private static func storedGain(in folder: URL) -> Decibels {
        guard
            let headroom = SongFile.peek(
                Headroom.self, from: folder.appending(path: "headroom.json"))
        else { return Decibels(0) }
        return Decibels(headroom.gainDB)
    }
}

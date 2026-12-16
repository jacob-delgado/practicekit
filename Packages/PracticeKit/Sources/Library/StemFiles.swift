import Audio
import Foundation
import PracticeVocabulary

/// A song's complete set of stem files.
///
/// FLAC stems are 24-bit, and 24-bit cannot hold the peaks above full scale a
/// separated stem can have, so the stems were scaled down together before
/// storing, and the journal keeps by how much (``SongFacts/stemsGainDB``).
/// Playback undoes ``storedGain`` to restore the separation exactly.
public struct StemFiles: Equatable, Sendable {
    private let drums: URL
    private let bass: URL
    private let other: URL
    private let vocals: URL

    /// The gain applied to every stem when it was stored.
    public let storedGain: Decibels

    /// The four stems' files, stored scaled by `storedGain`, taken as
    /// given: nothing is read or checked. ``find(in:storedGain:fileManager:)``
    /// finds them in a folder of a song's tracks instead.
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

    /// The four stems' files in the folder of a song's tracks `folder`,
    /// in FLAC as the app writes them, stored scaled by `storedGain`, taken
    /// as given: nothing is read or checked.
    public init(in folder: URL, storedGain: Decibels) {
        func file(_ stem: Stem) -> URL { folder.appending(path: "\(stem.rawValue).flac") }
        self.init(
            drums: file(.drums), bass: file(.bass), other: file(.other), vocals: file(.vocals),
            storedGain: storedGain)
    }

    /// The complete stem set in a folder of tracks, stored at
    /// `storedGain`: all four in FLAC, as the app writes them, or none.
    public static func find(
        in folder: URL, storedGain: Decibels, fileManager: FileManager = .default
    ) -> StemFiles? {
        let stems = StemFiles(in: folder, storedGain: storedGain)
        let complete = Stem.allCases.allSatisfy {
            fileManager.fileExists(atPath: stems.url(for: $0).path(percentEncoded: false))
        }
        return complete ? stems : nil
    }

    /// Whether `folder` holds all four stems.
    public static func isComplete(_ folder: URL, fileManager: FileManager = .default) -> Bool {
        find(in: folder, storedGain: Decibels(0), fileManager: fileManager) != nil
    }
}

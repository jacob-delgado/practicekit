import Audio
import Foundation
import PracticeVocabulary

/// A song's complete set of stem files.
///
/// FLAC stems are 24-bit, and 24-bit cannot hold the peaks above full scale a
/// separated stem can have, so the stems were scaled down together before
/// storing, and each file keeps by how much in its own tags
/// (``tag(_:storedAt:)``), so the gain goes wherever the tracks go: a
/// practice history lost, the tracks still play as they did. Playback and
/// export undo ``gainToUndo`` to restore the separation exactly.
public struct StemFiles: Equatable, Sendable {
    private let drums: URL
    private let bass: URL
    private let other: URL
    private let vocals: URL

    /// The gain applied to every stem when it was stored, as their tags
    /// say; nil for tracks whose tags say none, written before PracticeKit
    /// kept it with them, which play at the level they were stored at.
    public let storedGain: Decibels?

    /// The four stems' files, stored scaled by `storedGain`, taken as
    /// given: nothing is read or checked. ``find(in:fileManager:)`` finds
    /// them in a folder of a song's tracks instead.
    public init(drums: URL, bass: URL, other: URL, vocals: URL, storedGain: Decibels?) {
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

    /// The gain playback and export undo: the stored gain, or none for
    /// tracks that keep none.
    public var gainToUndo: Decibels { storedGain ?? Decibels(0) }

    /// The four stems' files in the folder of a song's tracks `folder`,
    /// in FLAC as the app writes them, stored scaled by `storedGain`, taken
    /// as given: nothing is read or checked.
    public init(in folder: URL, storedGain: Decibels?) {
        func file(_ stem: Stem) -> URL { folder.appending(path: "\(stem.rawValue).flac") }
        self.init(
            drums: file(.drums), bass: file(.bass), other: file(.other), vocals: file(.vocals),
            storedGain: storedGain)
    }

    /// The complete stem set in a folder of tracks, all four in FLAC, as
    /// the app writes them, or nil when one is missing; at the gain the
    /// drums' tags say, as all four keep the same. Throws when the drums'
    /// file can't be read as FLAC (`FLACComments.Failure`), or its gain
    /// isn't one (``Failure/gainUnreadable(_:)``).
    public static func find(
        in folder: URL, fileManager: FileManager = .default
    ) throws -> StemFiles? {
        guard isComplete(folder, fileManager: fileManager) else { return nil }
        let drums = StemFiles(in: folder, storedGain: nil).url(for: .drums)
        return StemFiles(in: folder, storedGain: try storedGain(of: drums))
    }

    /// Whether `folder` holds all four stems, their files alone looked
    /// for, never read.
    public static func isComplete(_ folder: URL, fileManager: FileManager = .default) -> Bool {
        let stems = StemFiles(in: folder, storedGain: nil)
        return Stem.allCases.allSatisfy {
            fileManager.fileExists(atPath: stems.url(for: $0).path(percentEncoded: false))
        }
    }
}

extension StemFiles {
    /// Why a set of stems couldn't be found.
    public enum Failure: Error, Equatable {
        /// The drums' tags hold `value` for their gain, which isn't one.
        case gainUnreadable(String)
    }

    /// The comment each stem's FLAC keeps its stored gain in,
    /// ReplayGain-style (`-1.234 dB`), under a name of PracticeKit's own:
    /// other players apply ReplayGain's names, which would play the
    /// stems at their separated level, too loud for a 24-bit file.
    private static let gainField = "PRACTICEKIT_STORED_GAIN"

    /// Keeps `gain`, the gain the stem file `file` was stored at, in its
    /// tags, as import writes each stem.
    public static func tag(_ file: URL, storedAt gain: Decibels) throws {
        try FLACComments.set(gainField, to: String(format: "%.3f dB", gain.value), in: file)
    }

    /// The gain the stem file `file`'s tags say it was stored at, with or
    /// without its "dB"; nil when they say none.
    private static func storedGain(of file: URL) throws -> Decibels? {
        guard let value = try FLACComments.value(of: gainField, in: file) else { return nil }
        var number = value.trimmingCharacters(in: .whitespaces)
        if number.lowercased().hasSuffix("db") {
            number = number.dropLast(2).trimmingCharacters(in: .whitespaces)
        }
        guard let decibels = Double(number), decibels.isFinite else {
            throw Failure.gainUnreadable(value)
        }
        return Decibels(decibels)
    }
}

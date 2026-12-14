import Foundation
import Separation

/// Why a song could not be imported, and whether importing it again can
/// help: a file that isn't audio stays so, while a model that wouldn't load
/// is downloaded again.
public enum ImportFailure: Error, Equatable, Sendable {
    /// Not a kind of file PracticeKit imports, such as a PDF.
    case notAudio
    /// Audio or video of a kind PracticeKit imports, but the Mac can't
    /// decode it.
    case unreadable
    /// The file has no sound in it.
    case silent
    /// The file isn't where it was, as on a disk since disconnected.
    case missing
    /// The library's disk filled up.
    case diskFull
    /// The separation model was damaged, and was put aside to be
    /// downloaded again.
    case modelUnavailable
    /// The separation model is whole but wouldn't start: short of memory,
    /// most likely. It is kept.
    case separatorCouldNotStart
    /// Anything else, which may not happen a second time.
    case unexpected

    /// Why an import that threw `error` failed.
    public init(_ error: any Error) {
        switch error {
        case SongImporter.Failure.unreadable: self = .unreadable
        case SongImporter.Failure.missing: self = .missing
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: self = .diskFull
        case let error as POSIXError where error.code == .ENOSPC: self = .diskFull
        case StemSeparator.Failure.emptyAudio: self = .silent
        case StemSeparator.Failure.modelUnavailable: self = .modelUnavailable
        case SeparationModel.Failure.couldNotStart: self = .separatorCouldNotStart
        default: self = .unexpected
        }
    }

    /// The sentence the import screen shows, and VoiceOver says: what
    /// happened, then what to do, naming the row's command (`again`).
    public func explanation(naming again: ImportQueue.Again) -> String {
        let command = again.name
        return switch self {
        case .notAudio:
            "PracticeKit can't import this kind of file. Choose a song file (M4A, MP3, WAV, FLAC or AIFF) or a video (MOV or MP4)."
        case .unreadable: "This file isn't audio PracticeKit can read."
        case .silent: "This file has no sound in it."
        case .missing:
            "PracticeKit can't find this file. If it's on a disk that was disconnected, connect it, then choose \(command)."
        case .diskFull:
            "There isn't enough free space on the disk for this song. Make room, then choose \(command)."
        case .modelUnavailable:
            "The instrument separator was damaged, so PracticeKit deleted it. Choose \(command) to download it again."
        case .separatorCouldNotStart:
            "The instrument separator couldn't start, which can happen when the Mac is short of memory. Quit apps you aren't using, then choose \(command)."
        case .unexpected:
            "Something went wrong while importing. Choose \(command) to try once more."
        }
    }

    /// Whether importing the same file again could end differently.
    public var canTryAgain: Bool {
        switch self {
        case .notAudio, .unreadable, .silent: false
        case .missing, .diskFull, .modelUnavailable, .separatorCouldNotStart, .unexpected: true
        }
    }
}

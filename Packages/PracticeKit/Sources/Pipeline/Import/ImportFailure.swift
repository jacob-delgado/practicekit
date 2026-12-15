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
    /// The song being separated again was moved to the Trash meanwhile:
    /// its new tracks weren't saved.
    case songGone
    /// The separation model was damaged, and was put aside to be
    /// downloaded again.
    case modelUnavailable
    /// Anything else, which may not happen a second time.
    case unexpected

    /// Why an import that threw `error` failed. Each of the import's own
    /// errors is mapped case by case, so one added doesn't compile until
    /// it is; only an error from elsewhere is `unexpected` unless named.
    public init(_ error: any Error) {
        switch error {
        case let failure as SongImporter.Failure: self.init(failure)
        case let failure as StemSeparator.Failure: self.init(failure)
        case let failure as SeparationModel.Failure: self.init(failure)
        case let error as CocoaError where error.code == .fileWriteOutOfSpace: self = .diskFull
        case let error as POSIXError where error.code == .ENOSPC: self = .diskFull
        default: self = .unexpected
        }
    }

    private init(_ failure: SongImporter.Failure) {
        switch failure {
        case .unreadable: self = .unreadable
        case .missing: self = .missing
        case .songGone: self = .songGone
        // Never said as a failure: the runner says the song is in, partly.
        case .tracksInWithout: self = .unexpected
        }
    }

    private init(_ failure: StemSeparator.Failure) {
        switch failure {
        case .emptyAudio: self = .silent
        case .modelUnavailable: self = .modelUnavailable
        case .separationFailed: self = .unexpected
        }
    }

    private init(_ failure: SeparationModel.Failure) {
        switch failure {
        // Never said: the runner puts the song back in line for the model,
        // whose box says why.
        case .notReady: self = .unexpected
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
        case .songGone:
            "The song was moved to the Trash as it was separated again, so its new tracks weren't saved. Choose \(command) to import this file as a new song."
        case .modelUnavailable:
            "The instrument separator was damaged, so PracticeKit deleted it. Choose \(command) to download it again."
        case .unexpected:
            "Something went wrong while importing. Choose \(command) to try once more."
        }
    }

    /// Whether importing the same file again could end differently.
    public var canTryAgain: Bool {
        switch self {
        case .notAudio, .unreadable, .silent: false
        case .missing, .diskFull, .songGone, .modelUnavailable, .unexpected: true
        }
    }
}

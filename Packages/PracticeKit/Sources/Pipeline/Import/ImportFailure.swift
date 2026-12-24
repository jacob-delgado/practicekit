import Foundation
import Library
import Separation

/// Why a song could not be imported, and whether importing it again can
/// help: a file that isn't audio stays so, while a model that wouldn't load
/// is downloaded again.
public enum ImportFailure: Error, Equatable, Sendable {
    /// Not a kind of file PracticeKit imports, such as a PDF.
    case notAudio
    /// A song protected from copying, as Apple Music's are (`.m4p`),
    /// which no Mac app can read.
    case protected
    /// Audio or video of a kind PracticeKit imports, but the Mac can't
    /// decode it.
    case unreadable
    /// The file has no sound in it.
    case silent
    /// The file isn't where it was, as on a disk since disconnected.
    case missing
    /// The library's disk filled up.
    case diskFull
    /// The library couldn't be reached to save the song: its disk
    /// disconnected, most likely.
    case libraryGone
    /// The song whose tracks were being made again was moved to the Trash
    /// meanwhile: its new tracks weren't saved.
    case songInTheTrash
    /// The song titled as the string, whose tracks were being made
    /// again, was moved out of the library meanwhile, to `now`, or
    /// deleted (nil): its new tracks weren't saved.
    case songGone(String, now: URL?)
    /// The separation model was damaged, and was deleted to be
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
        case .libraryGone: self = .libraryGone
        case .songInTheTrash: self = .songInTheTrash
        case .songGone(let name, let now): self = .songGone(name, now: now)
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
        refusal ?? whatToDo(naming: again.name)
    }

    /// Why a file can never be imported, and what to choose instead; nil
    /// for a failure that may not happen twice.
    private var refusal: String? {
        switch self {
        case .notAudio:
            "PracticeKit can't import this kind of file. Choose a song file (M4A, MP3, WAV, FLAC or AIFF) or a video (MOV or MP4)."
        case .protected:
            "This song is protected, as songs from Apple Music are, so PracticeKit can't read it. Import a copy you own, such as an MP3 or a song bought from the iTunes Store."
        case .unreadable:
            "This file isn't audio PracticeKit can read. Try another copy of the song, such as one saved as M4A or MP3."
        case .silent:
            "This file has no sound in it. Check that it's the file you meant, or choose another."
        case .missing, .diskFull, .libraryGone, .songInTheTrash, .songGone, .modelUnavailable,
            .unexpected:
            nil
        }
    }

    /// What happened, then what to do about a failure that may not happen
    /// twice, naming the row's `command`. A file refused for good says
    /// why instead (``refusal``), never this.
    private func whatToDo(naming command: String) -> String {
        switch self {
        case .missing:
            "PracticeKit can't find this file. If it's on a disk that was disconnected, connect it, then choose \(command)."
        case .diskFull:
            "There isn't enough free space on the disk for this song. Make room, then choose \(command)."
        case .libraryGone:
            "PracticeKit couldn't reach your library to save this song's new tracks. \(LibraryLocation.checkTheFolder) Then choose \(command)."
        case .songInTheTrash:
            "The song was moved to the Trash while PracticeKit made its tracks, so the new tracks weren't saved. Choose \(command) to import this file as a new song."
        case .songGone(let name, let now): Self.whereSongWent(name, now: now, command: command)
        case .modelUnavailable:
            "The instrument separator was damaged, so PracticeKit deleted it. Choose \(command) to download it again."
        case .unexpected, .notAudio, .protected, .unreadable, .silent:
            "Something went wrong while importing. Choose \(command) to try once more."
        }
    }

    /// What is said of the song `name`, gone from the library to `now`,
    /// or nowhere to be found (nil), as its tracks were made: where it
    /// is, and how to bring it back, or `command` to import it anew.
    private static func whereSongWent(_ name: String, now: URL?, command: String) -> String {
        guard let now else {
            return
                "“\(name)” was moved or deleted while PracticeKit made its tracks, so the new tracks weren't saved. Choose \(command) to import this file as a new song."
        }
        let folder = now.deletingLastPathComponent().lastPathComponent
        return
            "“\(name)” was moved out of your library while PracticeKit made its tracks, so the new tracks weren't saved. Its folder is now in “\(folder)”. Move it back into the Songs folder in your library, then choose \(command)."
    }

    /// Whether importing the same file again could end differently.
    public var canTryAgain: Bool {
        switch self {
        case .notAudio, .protected, .unreadable, .silent: false
        case .missing, .diskFull, .libraryGone, .songInTheTrash, .songGone, .modelUnavailable,
            .unexpected:
            true
        }
    }

    /// Whether the song it was importing into left the library, so
    /// importing the file again starts anew: it was moved, renamed or
    /// deleted, not its disk disconnected.
    public var songLeftTheLibrary: Bool {
        switch self {
        case .songInTheTrash, .songGone: true
        case .notAudio, .protected, .unreadable, .silent, .missing, .diskFull, .libraryGone,
            .modelUnavailable, .unexpected:
            false
        }
    }
}

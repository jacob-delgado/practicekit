import Foundation

/// The Export Practice Mixes sheet and the export it runs: whether the
/// sheet is open, and what it shows, the choices, an export running or
/// what one came to. An export runs only with the sheet open, Stop its
/// one way out; closed, the sheet keeps what it last showed, so it
/// doesn't change as it goes.
public struct ExportRun: Equatable, Sendable {
    /// What the sheet shows.
    public enum Mode: Equatable, Sendable {
        /// What to export and how.
        case choosing
        /// An export running, and how far it is.
        case exporting(Progress)
        /// What the export came to, stopped or not, and where its mixes
        /// are, to show in Finder.
        case finished(ExportReport, folder: URL?)
    }

    /// The song being exported, which of how many, and its mixes so far.
    public struct Progress: Equatable, Sendable {
        /// The song's name.
        public var song: String
        /// Which song it is, from 1.
        public var songNumber: Int
        /// How many songs the export makes mixes of.
        public var songCount: Int
        /// The song's mixes made so far.
        public var done: Int
        /// The song's mixes to make; 0 until they are counted.
        public var total: Int

        /// Song `songNumber` of `songCount`, named `song`, with `done` of
        /// its `total` mixes made.
        public init(
            song: String, songNumber: Int = 1, songCount: Int = 1, done: Int = 0, total: Int = 0
        ) {
            self.song = song
            self.songNumber = songNumber
            self.songCount = songCount
            self.done = done
            self.total = total
        }
    }

    /// What the sheet won't do in the mode it is in, which its buttons
    /// rule out.
    public enum Refusal: Error, Equatable {
        /// Export was asked for while the sheet wasn't open on its choices.
        case notChoosing
        /// The sheet was closed while an export ran.
        case exporting
    }

    /// What the sheet shows, or showed last.
    public private(set) var mode = Mode.choosing
    /// Whether the sheet is open.
    public private(set) var isOpen = false

    /// The sheet closed, on its choices.
    public init() {}

    /// The sheet open on `mode`, as a preview shows it.
    public init(openOn mode: Mode) {
        self.mode = mode
        isOpen = true
    }

    /// Opens the sheet on its choices, for a new export; an export
    /// running goes on, shown.
    public mutating func open() {
        if case .exporting = mode { return }
        mode = .choosing
        isOpen = true
    }

    /// Begins the export of `songs`, in order, from the choices.
    public mutating func start(songs: [String]) throws(Refusal) {
        guard isOpen, case .choosing = mode else { throw .notChoosing }
        mode = .exporting(Progress(song: songs.first ?? "", songCount: songs.count))
    }

    /// The export moved on to `song`, number `number` of its songs; once
    /// it has ended, nothing changes.
    public mutating func reach(_ song: String, number: Int) {
        guard case .exporting(let progress) = mode else { return }
        mode = .exporting(Progress(song: song, songNumber: number, songCount: progress.songCount))
    }

    /// The song being exported has made `done` of its `total` mixes; once
    /// the export has ended, nothing changes.
    public mutating func count(made done: Int, of total: Int) {
        guard case .exporting(var progress) = mode else { return }
        progress.done = done
        progress.total = total
        mode = .exporting(progress)
    }

    /// The export ended with `report`, its mixes in `folder`; with none
    /// running, nothing changes.
    public mutating func end(with report: ExportReport, folder: URL?) {
        guard case .exporting = mode else { return }
        mode = .finished(report, folder: folder)
    }

    /// Closes the sheet, by Cancel or Done; refused while an export runs.
    public mutating func close() throws(Refusal) {
        if case .exporting = mode { throw .exporting }
        isOpen = false
    }
}

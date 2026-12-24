import Foundation
import Library

/// The Export Practice Mixes sheet and the export it runs: whether the
/// sheet is open, and what it shows, the choices, an export running or
/// stopping, or what one came to. An export runs only with the sheet
/// open, Stop its one way out, and Quit's (``stopToQuit()``); closed,
/// the sheet keeps what it last showed, so it doesn't change as it
/// goes. Each transition answers
/// every mode, so a new one asks each for a decision.
public struct ExportRun: Equatable, Sendable {
    /// What the sheet shows.
    public enum Mode: Equatable, Sendable {
        /// What to export and how.
        case choosing
        /// An export running, and how far it is.
        case exporting(Progress)
        /// An export stopped, making the mix in hand, where it was.
        case stopping(Progress)
        /// An export stopped for PracticeKit to quit, making the mix in
        /// hand, where it was: once it is made the sheet closes, and
        /// PracticeKit quits.
        case stoppingToQuit(Progress)
        /// What the export came to, stopped or not, and where its mixes
        /// are, to show in Finder or copy.
        case finished(ExportReport, mixes: Mixes)
    }

    /// Where an export's mixes are, for its end to offer them.
    public enum Mixes: Equatable, Sendable {
        /// None to show: its one song gone, or none made.
        case none
        /// One song's, in its mixes folder, to show in Finder.
        case inFolder(URL)
        /// Many songs', each in its own song's folder, to copy into one
        /// folder the person chooses: not yet, copying, or copied.
        case ofSongs(MixesCopy.State)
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
        /// The mixes the songs before this one made.
        public var madeBefore: Int
        /// The whole export's mixes, as counted before it began; 0 when it
        /// began before they were counted.
        public var mixCount: Int

        /// The whole export's mixes made so far.
        public var mixesMade: Int { madeBefore + done }

        /// The whole export's mixes to make, one bar's worth: as counted,
        /// or more once the songs make more than was, so the bar stretches
        /// rather than overfills. 0 when uncounted.
        public var mixesToMake: Int {
            mixCount == 0 ? 0 : max(mixCount, madeBefore + total)
        }

        /// What the bar has come to: "Song 3 of 14 · 21 of 112 mixes",
        /// or "21 of 112 mixes" for one song.
        public var counted: String {
            let mixes = "\(mixesMade) of \(mixesToMake) mixes"
            return songCount > 1 ? "Song \(songNumber) of \(songCount) · \(mixes)" : mixes
        }

        /// Song `songNumber` of `songCount`, named `song`, with `done` of
        /// its `total` mixes made, after the `madeBefore` of the songs
        /// before, of the whole export's `mixCount`.
        public init(
            song: String, songNumber: Int = 1, songCount: Int = 1, done: Int = 0, total: Int = 0,
            madeBefore: Int = 0, mixCount: Int = 0
        ) {
            self.song = song
            self.songNumber = songNumber
            self.songCount = songCount
            self.done = done
            self.total = total
            self.madeBefore = madeBefore
            self.mixCount = mixCount
        }
    }

    /// What the sheet won't do in the mode it is in, which its buttons
    /// rule out: its caller reports one (`Mistake.report`).
    public enum Refusal: Error, Equatable {
        /// Export was asked for while the sheet wasn't open on its choices.
        case notChoosing
        /// The sheet was closed while an export ran or stopped.
        case exporting
        /// Mixes were to be copied where there are none to: no export of
        /// many songs ended, with the sheet open.
        case nothingToCopy
        /// The sheet was closed, or a copy begun, while a copy ran or
        /// stopped.
        case copying
        /// Export Again was asked for where no song failed or was left
        /// by Stop.
        case nothingToExportAgain
        /// Stop, or Quit's stop, was asked for with nothing running to
        /// stop: none ran, or what ran was stopping already, as Stop
        /// dims and Quit waits.
        case nothingToStop
    }

    /// What the sheet shows, or showed last.
    public private(set) var mode = Mode.choosing
    /// Whether the sheet is open.
    public private(set) var isOpen = false

    /// The export making mixes, as leaving would cut it short: running,
    /// or stopping once the mix in hand is made; nil while none is.
    public var makingMixes: LeavingQuestion.Export? {
        switch mode {
        case .exporting: .running
        case .stopping, .stoppingToQuit: .stopping
        case .choosing, .finished: nil
        }
    }

    /// What Quit does with the sheet as it is.
    public enum AtQuit: Equatable, Sendable {
        /// Nothing: the sheet is closed.
        case nothingOpen
        /// Closes it, on its choices or an export's end, then quits.
        case closes
        /// Asks first: what runs, the export or a copy of its mixes,
        /// stops if PracticeKit quits.
        case asks(Running)
        /// Stops what stops already, the export or a copy of its mixes,
        /// asking nothing, and quits once it ends (``stopToQuit()``).
        case stops
        /// Waits for what it stopped to end, Quit asked again changing
        /// nothing.
        case waits
    }

    /// What runs that Quit asks about.
    public enum Running: Equatable, Sendable {
        /// The export, making mixes.
        case export
        /// A copy of its mixes, into a folder the person chose.
        case copy
    }

    /// What Quit does with the sheet as it is: nothing closed; closes it
    /// on its choices or an export's end; asks first while an export, or
    /// a copy of its mixes, runs; stops what stops already, as the person
    /// chose; or waits, once it has.
    public var atQuit: AtQuit {
        guard isOpen else { return .nothingOpen }
        switch mode {
        case .exporting: return .asks(.export)
        case .finished(_, .ofSongs(.copying)): return .asks(.copy)
        case .stopping, .finished(_, .ofSongs(.stopping)): return .stops
        case .stoppingToQuit, .finished(_, .ofSongs(.stoppingToQuit)): return .waits
        case .choosing, .finished: return .closes
        }
    }

    /// Whether Stop has something to stop: an export, or a copy of its
    /// mixes, running.
    public var isStoppable: Bool {
        switch mode {
        case .exporting, .finished(_, .ofSongs(.copying)): true
        case .choosing, .stopping, .stoppingToQuit, .finished: false
        }
    }

    /// The sheet closed, on its choices.
    public init() {}

    /// The sheet open on `mode`, as a preview shows it.
    public init(openOn mode: Mode) {
        self.mode = mode
        isOpen = true
    }

    /// Opens the sheet on its choices, for a new export; an export, or a
    /// copy of its mixes, running or stopping goes on, shown.
    public mutating func open() {
        switch mode {
        case .exporting, .stopping, .stoppingToQuit, .finished(_, .ofSongs(.copying)),
            .finished(_, .ofSongs(.stopping)), .finished(_, .ofSongs(.stoppingToQuit)):
            break
        case .choosing, .finished:
            mode = .choosing
        }
        isOpen = true
    }

    /// Begins the export of `songs`, in order, from the choices: `mixes`
    /// of them, as counted, or 0 when they weren't yet.
    public mutating func start(songs: [String], mixes: Int = 0) throws(Refusal) {
        switch mode {
        case .choosing where isOpen:
            mode = .exporting(
                Progress(song: songs.first ?? "", songCount: songs.count, mixCount: mixes))
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            throw .notChoosing
        }
    }

    /// The export moved on to `song`, number `number` of its songs, the
    /// songs before it having made `madeBefore` mixes; one stopping stays
    /// on the song it stopped on, and once it has ended, nothing changes.
    public mutating func reach(_ song: String, number: Int, madeBefore: Int) {
        switch mode {
        case .exporting(let progress):
            mode = .exporting(
                Progress(
                    song: song, songNumber: number, songCount: progress.songCount,
                    madeBefore: madeBefore, mixCount: progress.mixCount))
        case .choosing, .stopping, .stoppingToQuit, .finished:
            break
        }
    }

    /// Song `number` has made `done` of its `total` mixes, the one in hand
    /// as it stops too. A count that comes in after the next song began is
    /// the song before's, and changes nothing, as does one once the
    /// export has ended.
    public mutating func count(made done: Int, of total: Int, onSong number: Int) {
        switch mode {
        case .exporting(let progress) where progress.songNumber != number,
            .stopping(let progress) where progress.songNumber != number,
            .stoppingToQuit(let progress) where progress.songNumber != number:
            break
        case .exporting(var progress):
            progress.done = done
            progress.total = total
            mode = .exporting(progress)
        case .stopping(var progress):
            progress.done = done
            progress.total = total
            mode = .stopping(progress)
        case .stoppingToQuit(var progress):
            progress.done = done
            progress.total = total
            mode = .stoppingToQuit(progress)
        case .choosing, .finished:
            break
        }
    }

    /// Song `number` ended having made `made` mixes, of the `counted` the
    /// count before the export gave it, failing partway, say: the whole
    /// export's count moves by the difference, so the bar never goes back
    /// and still ends full. An export uncounted, stopping or ended, or a
    /// song not the one in hand, changes nothing.
    public mutating func settle(song number: Int, made: Int, counted: Int) {
        switch mode {
        case .exporting(var progress) where progress.songNumber == number && progress.mixCount > 0:
            progress.mixCount = max(
                progress.mixCount + made - counted, progress.madeBefore + made)
            mode = .exporting(progress)
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            break
        }
    }

    /// Stop: the export ends once the mix in hand is made, and a copy of
    /// its mixes once the mix in hand is copied. Refused with none
    /// running, as Stop is offered only while one runs.
    public mutating func stop() throws(Refusal) {
        switch mode {
        case .exporting(let progress):
            mode = .stopping(progress)
        case .finished(let report, .ofSongs(.copying(let progress))):
            mode = .finished(report, mixes: .ofSongs(.stopping(progress)))
        case .choosing, .stopping, .stoppingToQuit, .finished:
            throw .nothingToStop
        }
    }

    /// Quit: the export, or a copy of its mixes, running or stopping ends
    /// once the mix in hand is made or copied, as Stop ends it, and then
    /// the sheet closes, for PracticeKit to quit. Refused with none
    /// running or stopping, or one stopping for Quit already, as Quit
    /// stops only what its `atQuit` finds.
    public mutating func stopToQuit() throws(Refusal) {
        switch mode {
        case .exporting(let progress), .stopping(let progress):
            mode = .stoppingToQuit(progress)
        case .finished(let report, .ofSongs(.copying(let progress))),
            .finished(let report, .ofSongs(.stopping(let progress))):
            mode = .finished(report, mixes: .ofSongs(.stoppingToQuit(progress)))
        case .choosing, .stoppingToQuit, .finished:
            throw .nothingToStop
        }
    }

    /// The export ended with `report`, its mixes where `mixes` says, the
    /// sheet closed if it stopped for PracticeKit to quit; with none
    /// running or stopping, nothing changes.
    public mutating func end(with report: ExportReport, mixes: Mixes) {
        switch mode {
        case .exporting, .stopping:
            mode = .finished(report, mixes: mixes)
        case .stoppingToQuit:
            mode = .finished(report, mixes: mixes)
            isOpen = false
        case .choosing, .finished:
            break
        }
    }

    /// Whether the export's end offers Export Again: songs failed, each
    /// said with what puts it right, then "export again", or Stop left
    /// songs unexported; the sheet open, and no copy of its mixes
    /// running.
    public var offersExportAgain: Bool {
        switch mode {
        case .finished(_, .ofSongs(.copying)), .finished(_, .ofSongs(.stopping)),
            .finished(_, .ofSongs(.stoppingToQuit)):
            false
        case .finished(let report, _): isOpen && (!report.problems.isEmpty || report.wasStopped)
        case .choosing, .exporting, .stopping, .stoppingToQuit: false
        }
    }

    /// Begins exporting `songs`, those of the export ended that failed or
    /// that Stop left, again, as Export Again does once a failure's cause
    /// is put right: the mixes made stay, so only the rest are made.
    /// Refused where it isn't offered (``offersExportAgain``).
    public mutating func startAgain(songs: [String]) throws(Refusal) {
        switch mode {
        case .finished(_, .ofSongs(.copying)), .finished(_, .ofSongs(.stopping)),
            .finished(_, .ofSongs(.stoppingToQuit)):
            throw .copying
        case .finished where offersExportAgain:
            mode = .exporting(Progress(song: songs.first ?? "", songCount: songs.count))
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            throw .nothingToExportAgain
        }
    }

    /// Begins copying a many-song export's mixes into one folder, once
    /// it has ended, and again once copied. Refused with none to copy:
    /// one song's export, or none ended with the sheet open; and while a
    /// copy runs or stops.
    public mutating func startCopy() throws(Refusal) {
        switch mode {
        case .finished(let report, .ofSongs(.notCopied)) where isOpen,
            .finished(let report, .ofSongs(.copied)) where isOpen:
            mode = .finished(report, mixes: .ofSongs(.copying(MixesCopy.Progress())))
        case .finished(_, .ofSongs(.copying)), .finished(_, .ofSongs(.stopping)),
            .finished(_, .ofSongs(.stoppingToQuit)):
            throw .copying
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            throw .nothingToCopy
        }
    }

    /// The copy has come to `progress`, the mix in hand as it stops too;
    /// with none running or stopping, nothing changes.
    public mutating func countCopy(_ progress: MixesCopy.Progress) {
        switch mode {
        case .finished(let report, .ofSongs(.copying)):
            mode = .finished(report, mixes: .ofSongs(.copying(progress)))
        case .finished(let report, .ofSongs(.stopping)):
            mode = .finished(report, mixes: .ofSongs(.stopping(progress)))
        case .finished(let report, .ofSongs(.stoppingToQuit)):
            mode = .finished(report, mixes: .ofSongs(.stoppingToQuit(progress)))
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            break
        }
    }

    /// The copy ended with `copy`, the export's end still shown, or the
    /// sheet closed if it stopped for PracticeKit to quit; with none
    /// running or stopping, nothing changes.
    public mutating func endCopy(with copy: MixesCopy.Report) {
        switch mode {
        case .finished(let report, .ofSongs(.copying)), .finished(let report, .ofSongs(.stopping)):
            mode = .finished(report, mixes: .ofSongs(.copied(copy)))
        case .finished(let report, .ofSongs(.stoppingToQuit)):
            mode = .finished(report, mixes: .ofSongs(.copied(copy)))
            isOpen = false
        case .choosing, .exporting, .stopping, .stoppingToQuit, .finished:
            break
        }
    }

    /// Closes the sheet, by Cancel or Done; refused while an export, or a
    /// copy of its mixes, runs or stops: the sheet says how it ends.
    public mutating func close() throws(Refusal) {
        switch mode {
        case .exporting, .stopping, .stoppingToQuit:
            throw .exporting
        case .finished(_, .ofSongs(.copying)), .finished(_, .ofSongs(.stopping)),
            .finished(_, .ofSongs(.stoppingToQuit)):
            throw .copying
        case .choosing, .finished:
            isOpen = false
        }
    }
}

import Foundation
import Library

/// A many-song export's mixes copied out of the library into one folder
/// the person chooses, to send on: each song's in a folder named for its
/// title, numbered as the Finder numbers a copy ("Intro 2") where an
/// earlier song of the copy has the name, whatever its case. Nothing
/// there is ever replaced, as the folder is the person's: the same mix
/// there already, under its name or numbered beside a file of its name,
/// is left as it is, and any other file of a mix's name kept, the mix
/// copied beside it numbered, as Finder's Keep Both does. Each mix is
/// copied to a hidden working file beside where it goes, then moved in,
/// never over an item there, so a copy stopped or failed leaves no part
/// of one. Its run
/// is ``ExportRun``'s, and ``ExportRunner/copyMixes(into:)`` does it.
public enum MixesCopy {
    /// Whether a many-song export's mixes are copied: not yet, being
    /// copied, stopping once the mix in hand is copied, for PracticeKit
    /// to quit or not, or copied, when they may be copied again.
    public enum State: Equatable, Sendable {
        /// Not copied since the export ended.
        case notCopied
        /// Being copied, as far as `Progress` says.
        case copying(Progress)
        /// Stopped, copying the mix in hand, where it was.
        case stopping(Progress)
        /// Stopped for PracticeKit to quit, copying the mix in hand, where
        /// it was: once it is copied the sheet closes, and PracticeKit
        /// quits.
        case stoppingToQuit(Progress)
        /// What the last copy came to.
        case copied(Report)
    }

    /// How far a copy is: the song whose mixes it copies, and how many
    /// mixes of all it copies are copied.
    public struct Progress: Equatable, Sendable {
        /// The song whose mixes are being copied; empty before the first.
        public var song: String
        /// The mixes copied so far.
        public var copied: Int
        /// Every mix the copy copies; 0 until they are counted.
        public var total: Int

        /// What the bar has come to: "21 of 112 mixes".
        public var counted: String { "\(copied) of \(total) mixes" }

        /// `copied` of `total` mixes copied, on `song`'s.
        public init(song: String = "", copied: Int = 0, total: Int = 0) {
            self.song = song
            self.copied = copied
            self.total = total
        }
    }

    /// What a copy came to: how many of its mixes it copied into the
    /// folder chosen, and into which song folders there, what went wrong,
    /// and whether it was stopped.
    public struct Report: Equatable, Sendable {
        /// The folder chosen.
        public let folder: URL
        /// The mixes copied.
        public let copied: Int
        /// The mixes there were to copy.
        public let total: Int
        /// The mixes not copied as the same was there already.
        public let alreadyThere: Int
        /// The mixes copied beside a file of their name, kept.
        public let keptBeside: Int
        /// The song folders, by name, where mixes were copied beside a
        /// file of their name, in order.
        public let keptBesideIn: [String]
        /// Each song whose mixes couldn't be copied, a sentence each, with
        /// what to do.
        public let problems: [String]
        /// The songs whose mixes weren't copied as the export was stopped
        /// before it reached them, in order.
        public let notExported: [String]
        /// The songs' folders in the one chosen that mixes went in, in
        /// order, for Finder to show.
        public let folders: [URL]
        /// Whether Stop ended it.
        public let wasStopped: Bool

        /// `copied` of `total` mixes copied into `folder`, in `folders`
        /// there, `keptBeside` of them beside a file of their name in the
        /// song folders `keptBesideIn`, and `alreadyThere` there already,
        /// with `problems`, those of the songs `notExported` left out,
        /// stopped or not.
        public init(
            into folder: URL, copied: Int = 0, of total: Int = 0, alreadyThere: Int = 0,
            keptBeside: Int = 0, in keptBesideIn: [String] = [], problems: [String] = [],
            notExported: [String] = [], folders: [URL] = [], wasStopped: Bool = false
        ) {
            self.folder = folder
            self.copied = copied
            self.total = total
            self.alreadyThere = alreadyThere
            self.keptBeside = keptBeside
            self.keptBesideIn = keptBesideIn
            self.problems = problems
            self.notExported = notExported
            self.folders = folders
            self.wasStopped = wasStopped
        }

        /// The copy's end: "Copied 112 mixes into “Practice Mixes”.",
        /// "Copied 40 of 112 …" when some weren't, or that it was stopped,
        /// then the mixes already there, the files kept beside those
        /// copied, where, with how to send only this export's mixes, and
        /// the songs the export didn't reach, with what to do.
        public var summary: String {
            [ended, alreadyThereSaid, keptBesideSaid, notExportedSaid].compactMap(\.self)
                .joined(separator: " ")
        }

        /// The songs left out as the export was stopped before them, up
        /// to three by name, and what to do; nil with none.
        private var notExportedSaid: String? {
            guard !notExported.isEmpty else { return nil }
            let one = notExported.count == 1
            let named = ExportPlan.named(notExported)
            return "\(named) \(one ? "wasn't" : "weren't") exported, as the export was stopped, "
                + "so \(one ? "its" : "their") mixes weren't copied. Click Export Again, then "
                + "Copy Mixes To… again."
        }

        /// The mixes there were to copy, less those already there.
        private var toCopy: Int { total - alreadyThere }

        /// How the copy ended.
        private var ended: String {
            if wasStopped {
                return copied == 0
                    ? "Stopped before any mixes were copied."
                    : "Stopped after copying \(copied) of \(ExportPlan.mixes(toCopy))."
            }
            let isWhole = problems.isEmpty && notExported.isEmpty
            if copied == 0 {
                if alreadyThere > 0, isWhole {
                    return "Every mix was already there in “\(folder.lastPathComponent)”."
                }
                return isWhole ? "There were no mixes to copy." : "No mixes were copied."
            }
            let mixes =
                copied == toCopy
                ? ExportPlan.mixes(copied) : "\(copied) of \(ExportPlan.mixes(toCopy))"
            return "Copied \(mixes) into “\(folder.lastPathComponent)”."
        }

        /// The mixes already there, unless every one was; nil with none.
        private var alreadyThereSaid: String? {
            guard alreadyThere > 0,
                copied > 0 || wasStopped || !problems.isEmpty || !notExported.isEmpty
            else {
                return nil
            }
            return alreadyThere == 1
                ? "1 mix was already there." : "\(alreadyThere) mixes were already there."
        }

        /// The files of a mix's name kept, in which song folders, the mix
        /// beside, and how to send only this export's mixes; nil with none.
        private var keptBesideSaid: String? {
            guard keptBeside > 0 else { return nil }
            let kept =
                keptBeside == 1
                ? "a file there already had a mix's name. It was kept, and the new mix copied "
                    + "beside it, its name ending in a number."
                : "\(keptBeside) files there already had mixes' names. They were kept, and the "
                    + "new mixes copied beside them, their names ending in a number."
            let said =
                keptBesideIn.isEmpty
                ? kept.prefix(1).uppercased() + kept.dropFirst()
                : "In \(ExportPlan.named(keptBesideIn)), \(kept)"
            return said
                + " To send only this export's mixes, click Copy Mixes To… and choose an empty "
                + "folder."
        }
    }

    /// Copies the mixes of `songs` that `options`, adapted to each song's
    /// tuning as its export was, make (``SongExporter/Options/made(for:)``)
    /// into `folder`, telling `progress` as each mix is copied. A song
    /// whose mixes can't be read or copied is said and the rest go on,
    /// but for a full disk, which ends the copy; a folder that can't be
    /// written in ends it before it begins. Stopped, it ends once the mix
    /// in hand is copied.
    @concurrent
    static func copy(
        _ songs: [Song], options: SongExporter.Options, into folder: URL,
        notExported: [String] = [], progress: @escaping @Sendable (Progress) -> Void
    ) async -> Report {
        guard FileManager.default.isWritableFile(atPath: folder.path(percentEncoded: false)) else {
            return Report(into: folder, problems: [lockedFolder(folder)])
        }
        var problems: [String] = []
        var listed: [(song: Song, mixes: [String])] = []
        for song in songs {
            do {
                let mixes = try options.adapted(to: song).made(for: song)
                if !mixes.isEmpty { listed.append((song, mixes)) }
            } catch {
                problems.append(explanation(of: error, for: song.name, in: folder))
            }
        }
        var copying = Copying(
            folder: folder, total: listed.reduce(0) { $0 + $1.mixes.count }, problems: problems,
            notExported: notExported, progress: progress)
        for (song, mixes) in listed where !copying.hasEnded {
            copying.copy(mixes, of: song)
        }
        return copying.report
    }

    /// Why `song`'s mixes weren't copied into `folder` after `error`, and
    /// what to do, naming the button that does it.
    public static func explanation(
        of error: any Error, for song: String, in folder: URL
    ) -> String {
        let chosen = "“\(folder.lastPathComponent)”"
        return switch ExportFailure(error) {
        case .mixesNotRead:
            "\(song)'s mixes folder couldn't be read, so its mixes weren't copied. "
                + "\(LibraryLocation.checkTheFolder) Then click Copy Mixes To… again."
        case .diskFull:
            "The mixes of \(song) couldn't be copied, as the disk \(chosen) is on is full. Free "
                + "up some space on it, then click Copy Mixes To… again."
        case .notAllowed:
            "The mixes of \(song) couldn't be copied, as its folder in \(chosen) can't be "
                + "changed. Unlock it in Finder, or click Copy Mixes To… and choose another folder."
        case .songGone, .songChanged, .unexpected:
            "The mixes of \(song) couldn't be copied. Click Copy Mixes To… to try again."
        }
    }

    /// Why no mixes can go into `folder`, which can't be written in.
    private static func lockedFolder(_ folder: URL) -> String {
        "Mixes can't be copied into “\(folder.lastPathComponent)”, as it can't be changed. "
            + "Click Copy Mixes To… and choose another folder."
    }
}

/// A copy going, one song's mixes after another: how far it is, where
/// they went, and what went wrong.
private struct Copying {
    let folder: URL
    let total: Int
    var problems: [String]
    let notExported: [String]
    let progress: @Sendable (MixesCopy.Progress) -> Void
    private var copied = 0
    private var alreadyThere = 0
    private var keptBeside = 0
    private var keptBesideIn: [String] = []
    /// The song folders named so far, as a Mac's disk compares names.
    private var taken: Set<String> = []
    private var folders: [URL] = []
    private var wasStopped = false
    private var diskIsFull = false

    init(
        folder: URL, total: Int, problems: [String], notExported: [String],
        progress: @escaping @Sendable (MixesCopy.Progress) -> Void
    ) {
        self.folder = folder
        self.total = total
        self.problems = problems
        self.notExported = notExported
        self.progress = progress
    }

    /// Whether no more is copied: stopped, or the disk full.
    var hasEnded: Bool { wasStopped || diskIsFull }

    var report: MixesCopy.Report {
        MixesCopy.Report(
            into: folder, copied: copied, of: total, alreadyThere: alreadyThere,
            keptBeside: keptBeside, in: keptBesideIn, problems: problems,
            notExported: notExported, folders: folders, wasStopped: wasStopped)
    }

    /// Copies `mixes`, files in `song`'s mixes folder, into a folder of
    /// its own in the one chosen; one it made and put none in goes, if
    /// nothing else came into it.
    mutating func copy(_ mixes: [String], of song: Song) {
        guard !Task.isCancelled else {
            wasStopped = true
            return
        }
        let destination = folder.appending(path: name(for: song.name), directoryHint: .isDirectory)
        let isNew = !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false))
        var mixesHere = 0
        defer {
            if mixesHere > 0 {
                folders.append(destination)
            } else if isNew {
                // Fails, leaving it, if anything came into it since it was
                // made, as another window's copy or the person may have
                // put there, or if it isn't a folder, as a link to one on
                // a drive not connected isn't.
                _ = rmdir(destination.path(percentEncoded: false))
            }
        }
        progress(MixesCopy.Progress(song: song.name, copied: done, total: total))
        do {
            try FileManager.default.createDirectory(
                at: destination, withIntermediateDirectories: true)
            for mix in mixes {
                guard !Task.isCancelled else {
                    wasStopped = true
                    return
                }
                count(
                    try Self.copyWhole(
                        SongFolder.mixes(in: song.folder).appending(path: mix),
                        to: destination.appending(path: mix)),
                    in: destination)
                mixesHere += 1
                progress(MixesCopy.Progress(song: song.name, copied: done, total: total))
            }
        } catch {
            problems.append(MixesCopy.explanation(of: error, for: song.name, in: folder))
            diskIsFull = ExportFailure(error) == .diskFull
        }
    }

    /// The name of the folder for a song titled `title`: its title made
    /// one item's name, numbered where an earlier song has it or a file
    /// there does.
    private mutating func name(for title: String) -> String {
        let isTaken = { [taken, folder] (name: String) in
            taken.contains(Self.key(name)) || Self.isFile(folder.appending(path: name))
        }
        let name =
            ItemName.free(title, isTaken: isTaken) ?? ItemName.free("Song", isTaken: isTaken)
            ?? "Song"
        taken.insert(Self.key(name))
        return name
    }

    /// `name` as a Mac's disk compares it: whatever its case or the
    /// Unicode form of its accents.
    private static func key(_ name: String) -> String {
        name.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Whether `item` is there and isn't a folder, so no song's mixes go
    /// in it.
    private static func isFile(_ item: URL) -> Bool {
        var isFolder: ObjCBool = false
        return FileManager.default.fileExists(
            atPath: item.path(percentEncoded: false), isDirectory: &isFolder) && !isFolder.boolValue
    }

    /// The mixes done, copied or there already, for the bar.
    private var done: Int { copied + alreadyThere }

    /// Counts a mix where ``copyWhole(_:to:)`` put it in the song folder
    /// `destination`.
    private mutating func count(_ placed: Placed, in destination: URL) {
        switch placed {
        case .asNamed:
            copied += 1
        case .besideAFileKept:
            copied += 1
            keptBeside += 1
            if keptBesideIn.last != destination.lastPathComponent {
                keptBesideIn.append(destination.lastPathComponent)
            }
        case .alreadyThere:
            alreadyThere += 1
        }
    }

    /// Where a mix went: in under its name, beside a file of its name
    /// kept, or nowhere, the same being there already.
    private enum Placed {
        case asNamed
        case besideAFileKept
        case alreadyThere
    }

    /// Copies `source` to `final` whole: into a hidden working file beside
    /// it, then moved in. Nothing there is replaced: the same file there
    /// already, under its name or numbered beside one of its name, is left
    /// as it is, and any other of its name kept, the mix moved in beside
    /// it, numbered (``names(for:)``).
    private static func copyWhole(_ source: URL, to final: URL) throws -> Placed {
        let names = names(for: final)
        if isThere(source, among: names) { return .alreadyThere }
        let part = final.deletingLastPathComponent()
            .appending(path: ".\(UUID().uuidString).\(final.pathExtension)")
        defer { FileManager.default.removeWorkingItem(at: part) }
        try FileManager.default.copyItem(at: source, to: part)
        for name in names where try moveIn(part, at: name) {
            return name == final ? .asNamed : .besideAFileKept
        }
        throw CocoaError(.fileWriteFileExists)
    }

    /// `final`, then its name numbered as Finder's Keep Both numbers a
    /// copy, "… 2.flac" and on, each fitting a Mac's disks.
    private static func names(for final: URL) -> some Sequence<URL> {
        let folder = final.deletingLastPathComponent()
        let fileExtension = final.pathExtension.isEmpty ? "" : ".\(final.pathExtension)"
        return ItemName.numbered(
            final.deletingPathExtension().lastPathComponent,
            maximumBytes: ItemName.maximumBytes - fileExtension.utf8.count
        ).lazy.map { folder.appending(path: $0 + fileExtension) }
    }

    /// Whether the same as `source` is at one of `names`, up to the first
    /// not there: a mix copied before, maybe beside a file of its name.
    private static func isThere(_ source: URL, among names: some Sequence<URL>) -> Bool {
        let sourcePath = source.path(percentEncoded: false)
        for name in names {
            let path = name.path(percentEncoded: false)
            guard isAnyItem(at: path) else { return false }
            if FileManager.default.contentsEqual(atPath: sourcePath, andPath: path) { return true }
        }
        return false
    }

    /// Moves `part` in as `name`, unless an item is there, in one step
    /// that never replaces one. False where one is. A disk that can't
    /// refuse in the same step, as FAT, exFAT and a server's can't, is
    /// checked first instead.
    private static func moveIn(_ part: URL, at name: URL) throws -> Bool {
        let from = part.path(percentEncoded: false)
        let to = name.path(percentEncoded: false)
        if renamex_np(from, to, UInt32(RENAME_EXCL)) == 0 { return true }
        let code = errno
        switch code {
        case EEXIST:
            return false
        case ENOTSUP:
            guard !isAnyItem(at: to) else { return false }
            do {
                try FileManager.default.moveItem(at: part, to: name)
                return true
            } catch let error as CocoaError where error.code == .fileWriteFileExists {
                return false
            }
        default:
            throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
        }
    }

    /// Whether any item is at `path`, a link to nothing included.
    private static func isAnyItem(at path: String) -> Bool {
        var status = stat()
        return lstat(path, &status) == 0
    }
}

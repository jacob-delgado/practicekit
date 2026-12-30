import AVFoundation
import Analysis
import Audio
import Foundation
import Library
import PracticeVocabulary

/// Exports a song's practice mixes into its `mixes` folder: every variant
/// not already made, rendered, encoded, tagged with the title, album and
/// artwork, and moved in last.
public struct SongExporter: Sendable {
    /// What to export.
    public struct Options: Equatable, Sendable {
        /// The file format.
        public var format: AudioFileFormat = .aac
        /// The extra, slower speeds for the recipes that get them.
        public var slowerSpeeds: [Double] = [0.75]
        /// The loudness every mix is matched to, or nil to leave it.
        public var loudness: Loudness? = Loudness(-16)
        /// The extra key to make copies in, from the song's tuning, or zero.
        public var transpose = Semitones(0)
        /// Whether to make files again that already exist.
        public var replacesExisting = false
        /// The mixes, each a file's name in the song's mixes folder, never
        /// made again however `replacesExisting` is: those the export
        /// Export Again finishes made already.
        public var keeps: Set<String> = []

        /// The defaults: AAC, 75% copies, -16 LUFS, no transposition.
        public init() {}
    }

    /// Why a song could not be exported.
    public enum Failure: Error, Equatable {
        /// The song's stems are missing; import it again.
        case noStems
        /// The song's mixes folder couldn't be read, so what is in it is
        /// unknown: its drive is gone, or it can't be opened.
        case mixesNotRead
        /// The song's folder is gone: moved to the Trash as the export
        /// ran, or on a drive since disconnected. Nothing is made, so the
        /// folder isn't brought back for the library to list.
        case songGone
        /// The song's tracks were made again as it exported, by Separate
        /// Again: the mixes made from the earlier ones are put aside.
        case songChanged
    }

    /// What a song's export made: `files`, of the `total` mixes it had to
    /// make; fewer when it was stopped. And the mixes made before it
    /// that it `renamed` for the song's tempo now, or gave the song's
    /// artwork, changed since they were made: none made again.
    public struct Made: Equatable, Sendable {
        /// The mixes made, each a file in the song's mixes folder.
        public let files: [URL]
        /// The mixes the song had to make.
        public let total: Int
        /// The mixes made for a tempo the song no longer has, renamed and
        /// retagged for the one it has, where they now are.
        public let renamed: [URL]
        /// Why the mixes made or renamed have no cover art, though the
        /// song has a cover and their format carries one; nil when they
        /// have it, or the song has none.
        public let coverLeftOut: ExportReport.CoverLeftOut?
        /// The mixes made before the song's artwork changed, given it,
        /// their audio as it was.
        public let givenArtwork: [URL]
        /// The mixes made before the song's artwork changed that couldn't
        /// be given it, and still carry the artwork they were made with.
        public let artworkNotPut: [URL]

        /// `files` made of `total`, `renamed`, with no cover art where
        /// `coverLeftOut`, and the mixes `givenArtwork` the song's new
        /// artwork, or not, `artworkNotPut`.
        public init(
            files: [URL], total: Int, renamed: [URL] = [],
            coverLeftOut: ExportReport.CoverLeftOut? = nil, givenArtwork: [URL] = [],
            artworkNotPut: [URL] = []
        ) {
            self.files = files
            self.total = total
            self.renamed = renamed
            self.coverLeftOut = coverLeftOut
            self.givenArtwork = givenArtwork
            self.artworkNotPut = artworkNotPut
        }

        /// Whether every mix the song had to make was made.
        public var isWhole: Bool { files.count == total }
    }

    /// A song's export that failed, for `cause`, after `done` of its
    /// `total` mixes were made: `kept` of them stay in its mixes folder,
    /// none when the song is gone or its tracks changed.
    public struct Interrupted: Error {
        /// The mixes made before it failed.
        public let done: Int
        /// The mixes made that stay, each a file in the song's mixes
        /// folder.
        public let kept: [URL]
        /// The mixes the song had to make; 0 when it failed before they
        /// were counted.
        public let total: Int
        /// Why it failed.
        public let cause: any Error

        /// An export that failed for `cause` after `done` of `total`
        /// mixes, `kept` of them staying.
        public init(done: Int, kept: [URL], total: Int, cause: any Error) {
            self.done = done
            self.kept = kept
            self.total = total
            self.cause = cause
        }
    }

    /// Puts a file in the Trash, returning where it went.
    public typealias Trash = @Sendable (URL) throws -> URL

    private let options: Options
    let trashItem: Trash

    /// An exporter making files with `options`, putting aside with
    /// `trashItem` (``SongImporter/systemTrash`` in the app) the mixes
    /// made from tracks made again meanwhile. Asked for, never a default,
    /// so an exporter under test can't reach the Mac's Trash.
    public init(options: Options = Options(), trashItem: @escaping Trash) {
        self.options = options
        self.trashItem = trashItem
    }

    /// Makes every pending variant of `song`, reporting how many are done of
    /// how many, and returns the files made, after giving the mixes made
    /// before its artwork changed the new artwork
    /// (``Options/madeBeforeTheArtwork(of:)``). Cancelling stops between files
    /// and returns those already made, which stay. Throws
    /// ``Failure/songGone`` when the song's folder is gone, and
    /// ``Failure/songChanged`` when its tracks are made again as they are
    /// read. Failing once it has begun making mixes, it throws
    /// ``Interrupted``, saying how far it got; the mixes made from tracks
    /// made again meanwhile are put in the Trash, never kept as the song's.
    public func export(
        _ song: Song, progress: @escaping @Sendable (Int, Int) -> Void = { _, _ in }
    ) async throws -> Made {
        guard FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false))
        else { throw Failure.songGone }
        let tags = MixTags(song)
        let renamed = try await retag(tags)
        let artwork = try await giveArtwork(tags)
        let variants = try options.pending(for: song)
        guard !variants.isEmpty else {
            return Made(
                files: [], total: 0, renamed: renamed,
                coverLeftOut: tags.leavesCoverOut(of: renamed.count, as: options.format),
                givenArtwork: artwork.given, artworkNotPut: artwork.notPut)
        }
        guard let stemFiles = song.stems else { throw Failure.noStems }
        let tracks = Tracks(stemFiles)
        let stems = try Dictionary(
            uniqueKeysWithValues: Stem.allCases.map {
                ($0, try AudioFile.load(stemFiles.url(for: $0)))
            })
        let mixes = try Self.mixesFolder(of: song)
        var made: [URL] = []
        do {
            for (index, variant) in variants.enumerated() {
                guard !Task.isCancelled else { break }
                progress(index, variants.count)
                // Before each mix, so none is made from tracks replaced
                // as the last one was, or as they were read.
                guard !tracks.changed else { throw Failure.songChanged }
                made.append(
                    try await make(
                        variant, tagged: tags, from: stems, storedGain: stemFiles.gainToUndo,
                        in: mixes))
            }
            guard !tracks.changed else { throw Failure.songChanged }
        } catch {
            throw interrupted(song, made: made, of: variants.count, from: tracks, by: error)
        }
        progress(made.count, variants.count)
        return Made(
            files: made, total: variants.count, renamed: renamed,
            coverLeftOut: tags.leavesCoverOut(
                of: made.count + renamed.count, as: options.format),
            givenArtwork: artwork.given, artworkNotPut: artwork.notPut)
    }

    /// Renames and retags each mix of the song `tags` tags made for a
    /// tempo it no longer has (``Options/retagged(for:)``) for the one it
    /// has, its audio left as it is, then removes the earlier name.
    /// Returns where they went; stopped, it returns those renamed so far.
    private func retag(_ tags: MixTags) async throws -> [URL] {
        let song = tags.song
        let mixes = SongFolder.mixes(in: song.folder)
        var renamed: [URL] = []
        for (variant, name) in try options.retagged(for: song) {
            guard !Task.isCancelled else { break }
            let earlier = mixes.appending(path: name)
            let final = mixes.appending(
                path: variant.fileName(
                    title: song.name, tempo: song.tempo.bpm,
                    fileExtension: options.format.fileExtension))
            try await retag(earlier, as: final, variant: variant, tags: tags)
            try FileManager.default.removeItem(at: earlier)
            renamed.append(final)
        }
        return renamed
    }

    /// Gives the song `tags` tags its artwork, changed since some of its
    /// mixes were made (``Options/madeBeforeTheArtwork(of:)``), on each
    /// of those, its audio left as it is: none where the song's cover
    /// can't go in a mix, as a song with none gives none. A mix that
    /// can't be retagged keeps the artwork it had, to say, and the next
    /// export tries it again, as it is still older than the artwork.
    /// Stopped, it returns those given it so far.
    private func giveArtwork(_ tags: MixTags) async throws -> (given: [URL], notPut: [URL]) {
        guard tags.hasPicture else { return ([], []) }
        let mixes = SongFolder.mixes(in: tags.song.folder)
        var given: [URL] = []
        var notPut: [URL] = []
        for (variant, name) in try options.madeBeforeTheArtwork(of: tags.song) {
            guard !Task.isCancelled else { break }
            let mix = mixes.appending(path: name)
            do {
                try await retag(mix, as: mix, variant: variant, tags: tags)
                given.append(mix)
            } catch {
                // Kept as it was, with the artwork it had: said at the end.
                notPut.append(mix)
            }
        }
        return (given, notPut)
    }

    /// Writes `earlier`, the mix `variant`, again as `final`, tagged with
    /// `tags`, its audio left as it is: to a hidden working file beside
    /// `final`, then moved in as it, over the mix there, `earlier` too.
    private func retag(
        _ earlier: URL, as final: URL, variant: ExportVariant, tags: MixTags
    ) async throws {
        let format = options.format
        let part = final.deletingLastPathComponent().appending(
            path: ".\(UUID().uuidString).\(format.fileExtension)")
        defer { FileManager.default.removeWorkingItem(at: part) }
        switch format {
        case .mp3:
            try MP3Encoder.retag(earlier, as: part, tags: tags.mp3(for: variant))
        case _ where format.carriesTags:
            let metadata = tags.metadata(for: variant)
            // Runs to the end even when the export is stopped, as in
            // ``make(_:tagged:from:storedGain:in:)``.
            try await Task { try await tag(earlier, as: part, metadata: metadata) }.value
        default:
            try FileManager.default.copyItem(at: earlier, to: part)
        }
        try replace(final, with: part)
    }

    private func make(
        _ variant: ExportVariant, tagged tags: MixTags, from stems: [Stem: AudioSamples],
        storedGain: Decibels, in mixes: URL
    ) async throws -> URL {
        let song = tags.song
        let mix = try MixRenderer.render(
            stems, storedGain: storedGain, variant: variant, tuningOffset: song.tuningOffset,
            loudness: options.loudness)
        let format = options.format
        let name = variant.fileName(
            title: song.name, tempo: song.tempo.bpm, fileExtension: format.fileExtension)
        let final = mixes.appending(path: name)
        let part = mixes.appending(path: ".\(UUID().uuidString).\(format.fileExtension)")
        defer { FileManager.default.removeWorkingItem(at: part) }
        switch format {
        case .mp3:
            // LAME writes the ID3 tags as it encodes.
            try MP3Encoder.write(mix, to: part, tags: tags.mp3(for: variant))
            try replace(final, with: part)
        case _ where format.carriesTags:
            try AudioFile.write(mix, to: part, as: format)
            let tagged = mixes.appending(path: ".\(UUID().uuidString)-tagged.m4a")
            defer { FileManager.default.removeWorkingItem(at: tagged) }
            // Tagging copies the file as it is, quickly, and runs to the end
            // even when the export is stopped: AVFoundation stopped midway
            // can write its file after the cleanup here has run.
            let metadata = tags.metadata(for: variant)
            try await Task { try await tag(part, as: tagged, metadata: metadata) }.value
            try replace(final, with: tagged)
        default:
            try AudioFile.write(mix, to: part, as: format)
            try replace(final, with: part)
        }
        try removeEarlierFiles(of: variant, song: song, keeping: final)
        return final
    }

    private func tag(_ source: URL, as destination: URL, metadata: [AVMetadataItem]) async throws {
        guard
            let session = AVAssetExportSession(
                asset: AVURLAsset(url: source), presetName: AVAssetExportPresetPassthrough)
        else { throw AudioFile.WriteFailure.unsupported }
        session.metadata = metadata
        try await session.export(to: destination, as: .m4a)
    }

    /// The song's mixes folder, made if it has none yet, but never the
    /// song's folder: one gone meanwhile stays gone.
    private static func mixesFolder(of song: Song) throws -> URL {
        let mixes = song.folder.appending(path: "mixes")
        do {
            try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: false)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            // Made by an earlier export.
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            throw Failure.songGone
        }
        return mixes
    }

    /// Moves `file` in as `final`, replacing a mix there: one made by
    /// another window's export of the song since this one began too.
    private func replace(_ final: URL, with file: URL) throws {
        do {
            try FileManager.default.moveItem(at: file, to: final)
        } catch let error as CocoaError where error.code == .fileWriteFileExists {
            _ = try FileManager.default.replaceItemAt(final, withItemAt: file)
        }
    }

    /// The files in the song's mixes folder; none when it has none yet.
    static func existingFiles(in song: Song) throws -> [String] {
        let mixes = song.folder.appending(path: "mixes").path(percentEncoded: false)
        do {
            return try FileManager.default.contentsOfDirectory(atPath: mixes)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        } catch {
            throw Failure.mixesNotRead
        }
    }

    private func removeEarlierFiles(
        of variant: ExportVariant, song: Song, keeping final: URL
    ) throws {
        for name in try Self.existingFiles(in: song)
        where name != final.lastPathComponent
            && variant.names(name, fileExtension: options.format.fileExtension)
        {
            try FileManager.default.removeItem(
                at: final.deletingLastPathComponent().appending(path: name))
        }
    }
}

extension SongExporter {
    /// What exporting `songs` with `options` will make,
    /// counted away from the caller's actor before the export begins: each
    /// song's mixes not made yet, as ``Options/pending(for:)`` finds them,
    /// in the keys its tuning asks for. Counting stops when its task is
    /// cancelled.
    @concurrent
    public static func plan(
        _ songs: ExportPlan.Songs, options: Options
    ) async -> ExportPlan {
        var plan = ExportPlan(songs: songs, slowerSpeeds: options.slowerSpeeds)
        for song in songs.all {
            guard !Task.isCancelled else { break }
            do {
                let tuning = song.facts.tuning
                let songOptions = options.adapted(to: tuning)
                let every = ExportVariant.all(
                    transpose: songOptions.transpose, speeds: songOptions.slowerSpeeds)
                let toMake = try songOptions.pending(for: song).count
                plan.add(renamed: try songOptions.retagged(for: song).count)
                plan.add(givenArtwork: try songOptions.madeBeforeTheArtwork(of: song).count)
                plan.add(
                    song.id, toMake: toMake, kept: every.count - toMake,
                    retuning: ExportPlan.Retuning(tuning, of: song.name),
                    offPitch: song.tuningOffset.flatMap {
                        ExportPlan.OffPitch(song.name, recordedAt: RecordingPitch(offset: $0))
                    })
            } catch {
                // Not counted, and said so: its export says what to do.
                plan.addUncounted(song.id)
            }
        }
        return plan
    }
}

extension SongExporter.Options {
    /// The mixes of `song` these options make that are in its mixes
    /// folder at its tempo now, each a file's name there, in order: what
    /// its export made or kept. Throws
    /// ``SongExporter/Failure/mixesNotRead`` when the folder can't be
    /// read.
    func made(for song: Song) throws -> [String] {
        let existing = try SongExporter.existingFiles(in: song)
        let fileExtension = format.fileExtension
        let variants = ExportVariant.all(transpose: transpose, speeds: slowerSpeeds)
        return existing.filter { name in
            variants.contains {
                $0.names(name, fileExtension: fileExtension)
                    && $0.namesTempo(song.tempo.bpm, in: name, fileExtension: fileExtension)
            }
        }
        .sorted()
    }

    /// The mixes of `song` these options keep that were made before its
    /// artwork was written, carrying the artwork it had then, by
    /// variant, each a file's name in its mixes folder: those an export
    /// gives the artwork, never making them again. None where these
    /// options make every mix again, or their format carries no
    /// artwork. Throws ``SongExporter/Failure/mixesNotRead`` when the
    /// song's mixes folder can't be read.
    func madeBeforeTheArtwork(
        of song: Song
    ) throws -> [(variant: ExportVariant, file: String)] {
        guard !replacesExisting, MixTags.carriesCover(format),
            let written = song.coverArt?.written
        else { return [] }
        let mixes = song.folder.appending(path: "mixes")
        let variants = ExportVariant.all(transpose: transpose, speeds: slowerSpeeds)
        return try made(for: song).compactMap { name in
            guard Self.written(mixes.appending(path: name)).map({ $0 < written }) == true,
                let variant = variants.first(where: {
                    $0.names(name, fileExtension: format.fileExtension)
                })
            else { return nil }
            return (variant, name)
        }
    }

    /// When `file` was last written; nil when that can't be read.
    private static func written(_ file: URL) -> Date? {
        do {
            return try file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate
        } catch {
            // Gone since its folder was read, or unreadable: not said to
            // be older than the artwork, which would only be a guess.
            return nil
        }
    }

    /// The mixes of `song` made for a tempo it no longer has, by variant,
    /// each a file's name in its mixes folder: counted as made, to be
    /// renamed and retagged, never made again. None where these options
    /// make every mix again, or where the variant has its mix at the
    /// song's tempo already. Throws ``SongExporter/Failure/mixesNotRead``
    /// when the song's mixes folder can't be read.
    func retagged(for song: Song) throws -> [(variant: ExportVariant, file: String)] {
        guard !replacesExisting else { return [] }
        let existing = try SongExporter.existingFiles(in: song)
        let fileExtension = format.fileExtension
        let tempo = song.tempo.bpm
        return ExportVariant.all(transpose: transpose, speeds: slowerSpeeds).compactMap { variant in
            let files = existing.filter { variant.names($0, fileExtension: fileExtension) }
            guard
                !files.contains(where: {
                    variant.namesTempo(tempo, in: $0, fileExtension: fileExtension)
                }),
                let earlier = files.first
            else { return nil }
            return (variant, earlier)
        }
    }

    /// The variants of `song` still to make with these options. Throws
    /// ``SongExporter/Failure/mixesNotRead`` when the song's mixes folder
    /// can't be read.
    public func pending(for song: Song) throws -> [ExportVariant] {
        let existing = try SongExporter.existingFiles(in: song)
        let fileExtension = format.fileExtension
        let made = replacesExisting ? existing.filter(keeps.contains) : existing
        return ExportVariant.all(transpose: transpose, speeds: slowerSpeeds).filter { variant in
            !made.contains { variant.names($0, fileExtension: fileExtension) }
        }
    }

    /// These options for `song`: with copies in standard tuning too when
    /// it was recorded down-tuned or with a capo, as a person said.
    public func adapted(to song: Song) -> Self {
        adapted(to: song.facts.tuning)
    }

    /// These options for a song recorded as `tuning` says.
    func adapted(to tuning: SongTuning) -> Self {
        var options = self
        options.transpose = Semitones(Double((tuning.standardShift() ?? .none).semitones))
        return options
    }
}

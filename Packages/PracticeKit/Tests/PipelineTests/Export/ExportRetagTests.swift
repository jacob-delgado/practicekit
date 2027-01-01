import AVFoundation
import Audio
import AudioToolbox
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// A song's mixes made before its tempo was set or changed, or before
/// its artwork changed: renamed and retagged for the tempo it has now,
/// or given the new artwork, never made again, their audio left as it
/// was.
@MainActor
struct ExportRetagTests {
    /// The song in `workspace`'s library, imported from a tagged file.
    private static func importedSong(in workspace: Workspace) async throws -> Song {
        let file = try await workspace.writeTaggedSong(
            named: "Morning.m4a", title: "Morning Tone", artist: "The Sines",
            artwork: try CoverFixture.picture(as: .jpeg))
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: file)
        return try #require(try workspace.listed().first)
    }

    /// `song`, its tempo set to `bpm`.
    private static func at(_ song: Song, bpm: Double) -> Song {
        var facts = song.facts
        facts.tempo = SongTempo(confirmedBPM: bpm)
        return Song(
            id: song.id, folder: song.folder, stems: song.stems, facts: facts,
            coverArt: song.coverArt)
    }

    private static func options(_ format: AudioFileFormat) -> SongExporter.Options {
        var options = SongExporter.Options()
        options.format = format
        options.slowerSpeeds = []
        return options
    }

    /// The names of `files`.
    private static func names(of files: [URL]) -> [String] {
        files.map(\.lastPathComponent)
    }

    /// Dates each of `files` `date`, as if written then.
    private static func date(_ files: [URL], _ date: Date) throws {
        for file in files {
            try FileManager.default.setAttributes(
                [.modificationDate: date], ofItemAtPath: file.path(percentEncoded: false))
        }
    }

    /// `song`'s mixes made an hour ago with `format`, then its new
    /// cover, 64 pixels wide, saved now: the song as the library lists
    /// it then, and its mixes.
    static func newArtwork(
        after format: AudioFileFormat, in workspace: Workspace
    ) async throws -> (song: Song, mixes: [URL]) {
        let imported = try await importedSong(in: workspace)
        let mixes = try await SongExporter(
            options: options(format), trashItem: workspace.trash.trash
        ).export(imported).files
        try #require(!mixes.isEmpty)
        try date(mixes, .now - 3_600)
        try CoverArt.save(
            try CoverFixture.picture(as: .png, width: 64, height: 64), in: imported.folder)
        return (try #require(try workspace.listed().first), mixes)
    }

    private static func titleTag(of file: URL) async throws -> String? {
        let metadata = try await AVURLAsset(url: file).load(.commonMetadata)
        return try await metadata.first { $0.commonKey == .commonKeyTitle }?.load(.stringValue)
    }

    /// Setting a song's tempo leaves its mixes' audio as it was: export
    /// renames and retags each for the tempo it has now, makes none
    /// again, and changes no byte of its audio.
    @Test(arguments: [AudioFileFormat.aac, .mp3])
    func mixesMadeAtAnotherTempoAreRenamedNotMadeAgain(format: AudioFileFormat) async throws {
        // Arrange: every mix made at 152 BPM, then the tempo set to 76
        let workspace = try Workspace()
        defer { workspace.remove() }
        let imported = try await Self.importedSong(in: workspace)
        let exporter = SongExporter(options: Self.options(format), trashItem: workspace.trash.trash)
        let before = try await exporter.export(Self.at(imported, bpm: 152)).files
        try #require(!before.isEmpty)
        var audio: [String: Data] = [:]
        for file in before {
            let renamed = file.lastPathComponent.replacing(" - 152 BPM.", with: " - 76 BPM.")
            audio[renamed] = try StoredAudio.read(from: file)
        }
        try #require(audio.values.allSatisfy { !$0.isEmpty }, "the mixes' audio read")

        // Act
        let made = try await exporter.export(Self.at(imported, bpm: 76))

        // Assert: none made again; each renamed and retagged for 76 BPM,
        // its audio byte for byte as it was
        let mixes = SongFolder.mixes(in: imported.folder)
        let names = try FileManager.default.contentsOfDirectory(
            atPath: mixes.path(percentEncoded: false))
        #expect(made.files.isEmpty)
        #expect(made.renamed.count == before.count)
        #expect(Set(names) == Set(audio.keys))
        for (name, earlier) in audio {
            let file = mixes.appending(path: name)
            #expect(try StoredAudio.read(from: file) == earlier, "\(name)")
            #expect(try await Self.titleTag(of: file)?.hasSuffix(" (76 BPM)") == true, "\(name)")
        }
    }

    /// A song's artwork changed after its mixes were made: the next
    /// export puts the new artwork on each, makes none again, and changes
    /// no byte of their audio.
    @Test(arguments: [AudioFileFormat.aac, .mp3])
    func mixesMadeBeforeTheArtworkChangedTakeItTheirSoundKept(
        format: AudioFileFormat
    ) async throws {
        // Arrange: every mix made an hour before the new cover
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, mixes) = try await Self.newArtwork(after: format, in: workspace)
        var audio: [URL: Data] = [:]
        for mix in mixes { audio[mix] = try StoredAudio.read(from: mix) }
        try #require(audio.values.allSatisfy { !$0.isEmpty }, "the mixes' audio read")

        // Act
        let made = try await SongExporter(
            options: Self.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert: none made again; each with the new artwork, its audio
        // byte for byte as it was
        #expect(made.files.isEmpty)
        #expect(Set(made.givenArtwork.map(\.lastPathComponent)) == Set(Self.names(of: mixes)))
        #expect(made.artworkNotPut.isEmpty)
        for (mix, earlier) in audio {
            #expect(try StoredAudio.read(from: mix) == earlier, "\(mix.lastPathComponent)")
            let cover = try #require(await SongTags.read(from: mix).artwork)
            #expect(CoverFixture.read(cover).width == 64, "\(mix.lastPathComponent)")
        }
    }

    /// A mix given its song's new artwork is newer than it, so the next
    /// export leaves it alone, never giving it the artwork again and
    /// again: a retag writes its mix anew.
    @Test func mixesGivenTheNewArtworkAreLeftAloneByTheNextExport() async throws {
        // Arrange: every mix given the new artwork once
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, _) = try await Self.newArtwork(after: .aac, in: workspace)
        let exporter = SongExporter(options: Self.options(.aac), trashItem: workspace.trash.trash)
        let first = try await exporter.export(song)
        try #require(!first.givenArtwork.isEmpty)

        // Act
        let next = try await exporter.export(song)

        // Assert
        #expect(next.givenArtwork.isEmpty)
        #expect(next.files.isEmpty)
    }

    /// A mix dated the same moment as its song's new artwork, as a disk
    /// that keeps times to two seconds dates one made just before it, is
    /// taken to be made before it, and given it: at worst a mix that has
    /// it already is given it once more, never one left without it.
    @Test func aMixDatedAsTheNewArtworkIsGivenIt() async throws {
        // Arrange: every mix and the cover dated the same second
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (earlier, mixes) = try await Self.newArtwork(after: .aac, in: workspace)
        let cover = try #require(earlier.coverArt?.url)
        let second = Date.now.timeIntervalSinceReferenceDate.rounded(.down)
        let tick = Date(timeIntervalSinceReferenceDate: second)
        try Self.date(mixes + [cover], tick)
        let song = try #require(try workspace.listed().first)

        // Act
        let made = try await SongExporter(
            options: Self.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(Set(made.givenArtwork.map(\.lastPathComponent)) == Set(Self.names(of: mixes)))
    }

    /// A mix made after its song's artwork changed carries it already,
    /// and is left as it is.
    @Test func mixesMadeAfterTheArtworkChangedAreLeftAlone() async throws {
        // Arrange: every mix made, dated an hour after the new cover
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, mixes) = try await Self.newArtwork(after: .aac, in: workspace)
        try Self.date(mixes, .now + 3_600)
        var bytes: [URL: Data] = [:]
        for mix in mixes { bytes[mix] = try Data(contentsOf: mix) }

        // Act
        let made = try await SongExporter(
            options: Self.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.givenArtwork.isEmpty)
        for (mix, earlier) in bytes {
            #expect(try Data(contentsOf: mix) == earlier, "\(mix.lastPathComponent)")
        }
    }

    /// A mix that can't be retagged keeps its old artwork, and is named,
    /// never passed over unsaid; the rest take the new artwork.
    @Test func aMixThatCantTakeTheNewArtworkIsNamed() async throws {
        // Arrange: every mix made before the new cover, the first unreadable
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, mixes) = try await Self.newArtwork(after: .aac, in: workspace)
        let locked = try #require(mixes.first)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: locked.path(percentEncoded: false))

        // Act
        let made = try await SongExporter(
            options: Self.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.artworkNotPut.map(\.lastPathComponent) == [locked.lastPathComponent])
        #expect(
            Set(made.givenArtwork.map(\.lastPathComponent))
                == Set(Self.names(of: Array(mixes.dropFirst()))))
    }

    /// The sheet counts mixes made before their song's artwork changed,
    /// to give it to, and says so: Export has work to do, though every
    /// mix is made. A format that carries no artwork has none to give.
    @Test(arguments: [(AudioFileFormat.aac, true), (.flac, false)])
    func theSheetSaysMixesMadeBeforeTheArtworkChangedTakeIt(
        format: AudioFileFormat, takesIt: Bool
    ) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, mixes) = try await Self.newArtwork(after: format, in: workspace)

        // Act
        let plan = await SongExporter.plan(.chosen(song), options: Self.options(format))

        // Assert
        #expect(plan.filesToMake == 0)
        #expect(plan.filesGivenArtwork == (takesIt ? mixes.count : 0))
        #expect(plan.makesNothing == !takesIt)
        let said =
            "Puts the new artwork on \(mixes.count) mixes made before their song's artwork "
            + "changed. Their sound doesn't change."
        #expect(plan.sentence.contains(said) == takesIt)
    }

    /// The export's end says how many mixes took the new artwork, and
    /// names those that couldn't, with what to do: the runner's glue.
    @Test func theEndSaysTheMixesGivenTheNewArtworkAndNamesThoseNot() async throws {
        // Arrange: Harbor Road gives 3 mixes the new artwork, and not 1
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let mixes = (1...4).map { URL(filePath: "/mixes/Harbor Road - \($0).m4a") }
        let runner = ExportRunner(library: workspace.library) { _, _, _ in
            SongExporter.Made(
                files: [], total: 0, givenArtwork: Array(mixes.dropFirst()),
                artworkNotPut: [mixes[0]])
        }
        runner.open()

        // Act
        try await runner.start([song], options: Self.options(.aac)).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.summary == "Gave 3 mixes the new artwork.")
        #expect(
            report.notes == [
                "Harbor Road's mix “Harbor Road - 1.m4a” doesn't have the new artwork, as it "
                    + "couldn't be changed. Click Export Again to try once more. If it still "
                    + "can't be, it may be locked: select it in Finder, choose File › Get Info, "
                    + "and turn off Locked."
            ])
        #expect(runner.run.offersExportAgain)
    }

    /// The sheet counts a mix made at another tempo as made, to rename
    /// rather than make again, and says so: Export has work to do.
    @Test func theSheetSaysMixesAtAnotherTempoAreRenamedNotMadeAgain() async throws {
        // Arrange: every mix made at 152 BPM
        let workspace = try Workspace()
        defer { workspace.remove() }
        let imported = try await Self.importedSong(in: workspace)
        let options = Self.options(.aac)
        let made = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(Self.at(imported, bpm: 152)).files.count

        // Act: counted once the tempo is set to 76
        let plan = await SongExporter.plan(.chosen(Self.at(imported, bpm: 76)), options: options)

        // Assert
        #expect(plan.filesToMake == 0)
        #expect(plan.filesRenamed == made)
        #expect(!plan.makesNothing)
        #expect(!plan.everyMixIsMade)
        #expect(
            plan.sentence
                == "Every mix of Morning Tone is already made, in the song's “mixes” folder in "
                + "your library. To make every mix again, turn on “Replace mixes already made”."
                + "\n\nRenames \(made) mixes named with an old tempo to show the song's tempo, 76 BPM. "
                + "Their sound doesn't change.")
    }
}

/// Mixes named by an earlier version, which rounded a slowed mix's tempo
/// half to even, where the app reads it from the song's full speed in
/// whole BPM: a song at 118 BPM had its 75% mixes named 88 BPM, which
/// the player calls 89.
extension ExportRetagTests {
    /// `song`'s mixes made at 118 BPM, each 75% one then named as an
    /// earlier version named it, "- 88 BPM": the library as it left
    /// them. Returns each mix's name as this version gives it.
    private static func namedByTheEarlierRounding(
        _ song: Song, options: SongExporter.Options, in workspace: Workspace
    ) async throws -> Set<String> {
        let made = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(Self.at(song, bpm: 118)).files
        try #require(made.contains { $0.lastPathComponent.contains("@75%") })
        for file in made where file.lastPathComponent.contains("@75%") {
            let earlier = file.lastPathComponent.replacing(/\ - [0-9]+ BPM\./, with: " - 88 BPM.")
            try FileManager.default.moveItem(
                at: file, to: file.deletingLastPathComponent().appending(path: earlier))
        }
        return Set(made.map { $0.lastPathComponent.replacing(" - 88 BPM.", with: " - 89 BPM.") })
    }

    private static func mixNames(of song: Song) throws -> Set<String> {
        Set(
            try FileManager.default.contentsOfDirectory(
                atPath: SongFolder.mixes(in: song.folder).path(percentEncoded: false)))
    }

    /// An export renames each mix an earlier version named for 88 BPM to
    /// the 89 the app says, makes none again, says why, and leaves one
    /// mix of each, none named for the earlier tempo; made again, the
    /// same.
    @Test(arguments: [false, true])
    func mixesNamedByTheEarlierRoundingEndOneEachAtTheTempoSaid(
        madeAgain: Bool
    ) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let imported = try await Self.importedSong(in: workspace)
        var options = Self.options(.aac)
        options.slowerSpeeds = [0.75]
        let names = try await Self.namedByTheEarlierRounding(
            imported, options: options, in: workspace)
        options.replacesExisting = madeAgain

        // Act
        let plan = await SongExporter.plan(.chosen(Self.at(imported, bpm: 118)), options: options)
        let made = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(Self.at(imported, bpm: 118))

        // Assert
        #expect(try Self.mixNames(of: imported) == names)
        #expect(made.renamed.count == (madeAgain ? 0 : 4))
        #expect(plan.filesRenamed == (madeAgain ? 0 : 4))
        #expect(made.files.count == (madeAgain ? names.count : 0))
        #expect(
            plan.sentence.contains(
                "Renames 4 mixes an earlier version named with their tempo rounded another way "
                    + "to show the song's tempo, 118 BPM (89 at 75% speed).") != madeAgain,
            "\(plan.sentence)")
    }
}

/// The sheet's sentence on mixes renamed: at an old tempo, or named
/// before their song had one.
extension ExportRetagTests {
    /// A mix made before its song had a tempo, named without one, is
    /// renamed to show the tempo set since, and said so: never as a name
    /// that gave an old tempo it never gave.
    @Test func theSheetSaysMixesNamedWithoutATempoAreRenamedToGiveIt() async throws {
        // Arrange: every mix made while the song had no tempo
        let workspace = try Workspace()
        defer { workspace.remove() }
        let imported = try await Self.importedSong(in: workspace)
        var untimed = imported.facts
        untimed.tempo = SongTempo()
        let options = Self.options(.aac)
        let made = try await SongExporter(options: options, trashItem: workspace.trash.trash)
            .export(
                Song(
                    id: imported.id, folder: imported.folder, stems: imported.stems,
                    facts: untimed, coverArt: imported.coverArt)
            ).files.count

        // Act: counted once the tempo is set to 76
        let plan = await SongExporter.plan(.chosen(Self.at(imported, bpm: 76)), options: options)

        // Assert
        #expect(plan.filesRenamed == made)
        #expect(
            plan.sentence
                == "Every mix of Morning Tone is already made, in the song's “mixes” folder in "
                + "your library. To make every mix again, turn on “Replace mixes already made”."
                + "\n\nRenames \(made) mixes named without a tempo to show the song's tempo, 76 BPM. "
                + "Their sound doesn't change.")
    }

    /// Mixes of one song at its old tempo and another's named before it
    /// had one are renamed together, each said as what it is.
    @Test func theSheetSaysEachKindOfRenameApart() async throws {
        // Arrange: Morning Tone's mixes at 152 BPM, Evening Tone's with no
        // tempo
        let workspace = try Workspace()
        defer { workspace.remove() }
        let morning = try await Self.importedSong(in: workspace)
        let file = try await workspace.writeTaggedSong(
            named: "Evening.m4a", title: "Evening Tone", artist: "The Sines",
            artwork: try CoverFixture.picture(as: .jpeg))
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        )
        .importSong(from: file)
        let evening = try #require(try workspace.listed().first { $0.name == "Evening Tone" })
        var untimed = evening.facts
        untimed.tempo = SongTempo()
        let options = Self.options(.aac)
        let exporter = SongExporter(options: options, trashItem: workspace.trash.trash)
        let timed = try await exporter.export(Self.at(morning, bpm: 152)).files.count
        let named = try await exporter.export(
            Song(
                id: evening.id, folder: evening.folder, stems: evening.stems, facts: untimed,
                coverArt: evening.coverArt)
        ).files.count

        // Act: counted once each is set to 76
        let plan = await SongExporter.plan(
            .every([Self.at(morning, bpm: 76), Self.at(evening, bpm: 76)]), options: options)

        // Assert
        #expect(plan.filesRenamed == timed + named)
        #expect(
            plan.sentence.contains(
                "Renames \(timed + named) mixes to show their song's tempo: \(timed) named with "
                    + "an old tempo and \(named) named without one. Their sound doesn't change."))
    }
}

/// A mix's audio as it is stored, read with AudioToolbox.
private enum StoredAudio {
    /// AudioToolbox's refusal to read a mix, by its status.
    struct AudioFileFailure: Error, CustomStringConvertible {
        let status: OSStatus
        var description: String { "AudioToolbox refused the mix: status \(status)" }

        static func check(_ status: OSStatus) throws(AudioFileFailure) {
            guard status == noErr else { throw AudioFileFailure(status: status) }
        }
    }

    /// A mix's audio as it is stored, its packets read without decoding,
    /// on the calling thread: the tests' main actor, never the pool's.
    /// AVAssetReader's async packets each held a cooperative thread while
    /// Core Media waited for its reads, and three at once filled CI's
    /// three-core pool and stopped there (macOS 27.0.1, 2026-12-30).
    static func read(from file: URL) throws -> Data {
        var opened: AudioFileID?
        try AudioFileFailure.check(AudioFileOpenURL(file as CFURL, .readPermission, 0, &opened))
        let mix = try #require(opened)
        // Opened only to read: closing it can lose nothing.
        defer { _ = AudioFileClose(mix) }
        let packetCount = try property(
            kAudioFilePropertyAudioDataPacketCount, of: mix, as: UInt64.zero)
        let largestPacket = try property(
            kAudioFilePropertyPacketSizeUpperBound, of: mix, as: UInt32.zero)
        let packetsAtOnce: UInt32 = 1024
        var buffer = [UInt8](repeating: 0, count: Int(largestPacket * packetsAtOnce))
        var descriptions = [AudioStreamPacketDescription](
            repeating: AudioStreamPacketDescription(), count: Int(packetsAtOnce))
        var audio = Data()
        var next: Int64 = 0
        while next < packetCount {
            var bytes = UInt32(buffer.count)
            var packets = packetsAtOnce
            try AudioFileFailure.check(
                AudioFileReadPacketData(mix, false, &bytes, &descriptions, next, &packets, &buffer))
            guard packets > 0 else { break }
            audio.append(contentsOf: buffer[..<Int(bytes)])
            next += Int64(packets)
        }
        return audio
    }

    /// `mix`'s property `id`, of the type `initial` is.
    private static func property<Value: BitwiseCopyable>(
        _ id: AudioFilePropertyID, of mix: AudioFileID, as initial: Value
    ) throws -> Value {
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        try AudioFileFailure.check(AudioFileGetProperty(mix, id, &size, &value))
        return value
    }
}

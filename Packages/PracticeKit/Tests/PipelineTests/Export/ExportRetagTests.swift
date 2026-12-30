import AVFoundation
import Audio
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

    /// A mix's audio as it is stored, its packets read without decoding.
    private static func audio(of file: URL) async throws -> Data {
        let asset = AVURLAsset(url: file)
        let track = try #require(try await asset.loadTracks(withMediaType: .audio).first)
        let reader = try AVAssetReader(asset: asset)
        let packets = reader.outputProvider(
            for: AVAssetReaderTrackOutput(track: track, outputSettings: nil))
        try reader.start()
        var audio = Data()
        while let buffer = try await packets.next() {
            if case .dataBuffer(let block) = buffer.content { audio.append(contentsOf: block) }
        }
        return audio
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
    private static func newArtwork(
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
            audio[renamed] = try await Self.audio(of: file)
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
            #expect(try await Self.audio(of: file) == earlier, "\(name)")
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
        for mix in mixes { audio[mix] = try await Self.audio(of: mix) }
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
            #expect(try await Self.audio(of: mix) == earlier, "\(mix.lastPathComponent)")
            let cover = try #require(await SongTags.read(from: mix).artwork)
            #expect(CoverFixture.read(cover).width == 64, "\(mix.lastPathComponent)")
        }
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
        #expect(plan.sentence.hasSuffix(said) == takesIt)
    }

    /// `song`'s cover saved again as `cover`, now, as the library lists
    /// it then.
    private static func saving(
        _ cover: Data, for song: Song, in workspace: Workspace
    ) throws -> Song {
        try CoverArt.save(cover, in: song.folder)
        return try #require(try workspace.listed().first)
    }

    /// A new cover that isn't a picture can't go on the mixes made before
    /// it: the sheet never promises it, and says why, with what to do,
    /// so Export has nothing to do for it.
    @Test func aNewCoverThatIsntAPictureIsPromisedToNoMix() async throws {
        // Arrange: every mix made an hour before a cover that isn't one
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (earlier, mixes) = try await Self.newArtwork(after: .aac, in: workspace)
        let song = try Self.saving(Data("not a picture".utf8), for: earlier, in: workspace)

        // Act
        let plan = await SongExporter.plan(.chosen(song), options: Self.options(.aac))

        // Assert
        #expect(plan.filesGivenArtwork == 0)
        #expect(plan.makesNothing)
        #expect(
            plan.sentence.hasSuffix(
                "Morning Tone's new artwork isn't a picture PracticeKit can read, so it can't go "
                    + "on the \(mixes.count) mixes made before it. To change it, choose Morning "
                    + "Tone in the sidebar, then Song › Choose Artwork…; the next export gives "
                    + "them the artwork."))
    }

    /// Exported all the same, with another song, those mixes are said to
    /// lack the song's artwork, as mixes made without it are, never
    /// passed over as if every mix were as it should be.
    @Test func mixesANewCoverThatIsntAPictureCantGoOnAreSaid() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (earlier, _) = try await Self.newArtwork(after: .aac, in: workspace)
        let song = try Self.saving(Data("not a picture".utf8), for: earlier, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Self.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.givenArtwork.isEmpty)
        #expect(made.coverLeftOut == .notAPicture)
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
                == "Every mix of Morning Tone is already made, in “mixes” in the song's folder "
                + "in your library. To make them again, turn on “Replace mixes already made”. "
                + "Renames \(made) mixes whose names give the song's old tempo. Their sound "
                + "doesn't change.")
    }
}

import AVFoundation
import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// A song's mixes made before its tempo was set or changed: renamed and
/// retagged for the tempo it has now, never made again, their audio
/// left as it was.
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

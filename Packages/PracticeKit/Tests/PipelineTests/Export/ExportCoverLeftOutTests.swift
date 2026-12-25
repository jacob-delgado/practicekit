import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// A song's cover that can't go in its mixes: left out, the mixes made
/// all the same, and said at the export's end where a mix carries one.
@MainActor
struct ExportCoverLeftOutTests {
    private typealias Fixture = CoverFixture

    /// `song`, its tempo set to `bpm`.
    private static func at(_ song: Song, bpm: Double) -> Song {
        var facts = song.facts
        facts.tempo = SongTempo(confirmedBPM: bpm)
        return Song(
            id: song.id, folder: song.folder, stems: song.stems, facts: facts,
            coverArt: song.coverArt)
    }

    /// A cover that isn't a picture at all, as a damaged one, is left out
    /// of the mixes, which play the same, and the export says so where a
    /// mix carries a cover: an MP3's tag and an M4A's do, but FLAC and WAV
    /// mixes carry no tags, so nothing was left out of them.
    @Test(arguments: [
        (AudioFileFormat.mp3, true), (.aac, true), (.alac, true), (.flac, false), (.wav, false),
    ])
    func aCoverThatIsntAPictureIsLeftOutAndSaid(format: AudioFileFormat, said: Bool) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: Data("not a picture".utf8), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(try await Fixture.cover(in: made.files) == nil)
        #expect(made.coverLeftOut == said)
    }

    /// A cover that only begins as a JPEG or a PNG does, as one cut short
    /// or damaged, isn't a picture either: it never goes in as it is, for
    /// a player to show nothing, or for LAME to refuse and fail the song.
    /// It is left out, the mixes made all the same, and said.
    @Test(
        arguments: [
            Data([0xFF, 0xD8]), Data([0x89, 0x50, 0x4E, 0x47]),
            Data([0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 9, 9]),
        ], [AudioFileFormat.mp3, .aac])
    func aCoverThatOnlyBeginsAsAPictureIsLeftOutAndSaid(
        cover: Data, format: AudioFileFormat
    ) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: cover, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(format), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(try await Fixture.cover(in: made.files) == nil)
        #expect(made.coverLeftOut)
    }

    /// Mixes renamed for the song's tempo now, never made again, are
    /// retagged: their cover is left out the same, and said the same.
    @Test(arguments: [(AudioFileFormat.mp3, true), (.aac, true), (.flac, false)])
    func aCoverLeftOutOfMixesRenamedIsSaid(format: AudioFileFormat, said: Bool) async throws {
        // Arrange: every mix made at 152 BPM, then the tempo set to 76
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(withCover: Data("not a picture".utf8), in: workspace)
        let exporter = SongExporter(
            options: Fixture.options(format), trashItem: workspace.trash.trash)
        _ = try await exporter.export(Self.at(song, bpm: 152))

        // Act
        let made = try await exporter.export(Self.at(song, bpm: 76))

        // Assert: renamed, none made
        #expect(made.files.isEmpty)
        #expect(made.renamed.count == MixRecipe.all.count)
        #expect(made.coverLeftOut == said)
    }

    /// A song without a cover has nothing left out.
    @Test func aSongWithoutACoverHasNoneLeftOut() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Harbor Road.wav")
        _ = try await SongImporter(
            library: workspace.library, songs: workspace.songs, separator: FakeSeparator()
        ).importSong(from: file)
        let song = try #require(try workspace.listed().first)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(!made.coverLeftOut)
    }

    /// A song whose mixes were made without its cover, which can't be
    /// read as a picture, is said at the end, as something to know: its
    /// mixes are made, so it isn't a song that failed, to export again.
    @Test func mixesMadeWithoutTheirSongsCoverAreSaid() async throws {
        // Arrange: the second of two songs' cover isn't a picture
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map {
            try Fixture.untracked($0, in: workspace)
        }
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            SongExporter.Made(
                files: [URL(filePath: "/mixes/1.flac"), URL(filePath: "/mixes/2.flac")],
                total: 2, coverLeftOut: song.name == "Night Drive")
        }
        runner.open()

        // Act
        try await runner.start(songs, options: Fixture.options(.flac)).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.filesMade == 4)
        #expect(report.problems.isEmpty)
        #expect(
            report.notes == [
                "Night Drive's mixes have no cover art, as its cover can't be read as a "
                    + "picture. To add one, import a file of the song with cover art and "
                    + "choose Separate Again; its next export puts the cover in its mixes."
            ])
        #expect(!runner.run.offersExportAgain)
    }
}

import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import TestPictures
import Testing

/// A song's cover that can't go in its mixes: left out, the mixes made
/// all the same, and said at the export's end where a mix carries one.
@MainActor
@Suite(.timeLimit(.minutes(5)))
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
        #expect(made.coverLeftOut == (said ? .notAPicture : nil))
    }

    /// A cover that is only a JPEG's or a PNG's first bytes isn't a
    /// picture either: it never goes in as it is, for a player to show
    /// nothing, or for LAME to refuse and fail the song. It is left out,
    /// the mixes made all the same, and said.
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
        #expect(made.coverLeftOut == .notAPicture)
    }

    /// A cover of more pixels than a camera's photo, in a few kilobytes,
    /// as one made to exhaust memory as it's read would be, is refused
    /// before it is read whole, as a picture chosen is: left out of the
    /// mixes, and said.
    @Test func aCoverOfAbsurdlyManyPixelsIsLeftOut() async throws {
        // Arrange: 12,000 pixels square, 144 million
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(
            withCover: try PNGBytes.black(side: 12_000), in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(try await Fixture.cover(in: made.files) == nil)
        #expect(made.coverLeftOut == .notAPicture)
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
        #expect(made.coverLeftOut == (said ? .notAPicture : nil))
    }

    /// A song without a cover has nothing left out.
    @Test func aSongWithoutACoverHasNoneLeftOut() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        // A quarter second, as the cover tests' songs: a mix with no cover
        // is the same however long, and each moment is rendered per mix.
        let file = try workspace.writeSong(named: "Harbor Road.wav", seconds: 0.25)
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
        #expect(made.coverLeftOut == nil)
    }

    /// A cover whose file can't be read from the disk, as one a failing
    /// drive or another account's permissions keep, is left out the same,
    /// but said apart: it may be a picture, so Separate Again isn't what
    /// brings it.
    @Test func aCoverThatCantBeReadFromTheDiskIsSaidApart() async throws {
        // Arrange: the cover a picture, but its file can't be read
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try await Fixture.song(
            withCover: try Fixture.picture(as: .jpeg), in: workspace)
        let cover = try #require(song.coverArt?.url)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: cover.path)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.mp3), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.files.count == MixRecipe.all.count)
        #expect(made.coverLeftOut == .fileUnreadable)
    }

    /// A song whose mixes were made without its cover is said at the end,
    /// why in its words, as something to know: its mixes are made, so it
    /// isn't a song that failed, to export again. A cover that isn't a
    /// picture says what brings one, and what that costs; one that
    /// couldn't be read from the disk says only that.
    @Test func mixesMadeWithoutTheirSongsCoverAreSaid() async throws {
        // Arrange: the second song's cover isn't a picture, the third's
        // can't be read
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive", "Morning Light"].map {
            try Fixture.untracked($0, in: workspace)
        }
        let leftOut: [String: ExportReport.CoverLeftOut] = [
            "Night Drive": .notAPicture, "Morning Light": .fileUnreadable,
        ]
        let runner = ExportRunner(library: workspace.library) { song, _, _ in
            SongExporter.Made(
                files: [URL(filePath: "/mixes/1.mp3"), URL(filePath: "/mixes/2.mp3")],
                total: 2, coverLeftOut: leftOut[song.name])
        }
        runner.open()

        // Act
        try await runner.start(songs, options: Fixture.options(.mp3)).value

        // Assert
        guard case .finished(let report, _) = runner.run.mode else {
            Issue.record("Not finished: \(runner.run.mode)")
            return
        }
        #expect(report.filesMade == 6)
        #expect(report.problems.isEmpty)
        #expect(
            report.notes == [
                "Night Drive's mixes don't have its artwork, as its saved artwork isn't a "
                    + "picture PracticeKit can read. To add one, choose Night Drive in the "
                    + "sidebar, then Song › Choose Artwork…; the next export puts it on these "
                    + "mixes.",
                "Morning Light's mixes don't have its artwork, as its artwork couldn't be "
                    + "read from your library's disk. Check that the disk is connected, then "
                    + "export again.",
            ])
        #expect(!runner.run.offersExportAgain)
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
        let (earlier, mixes) = try await ExportRetagTests.newArtwork(after: .aac, in: workspace)
        let song = try Self.saving(Data("not a picture".utf8), for: earlier, in: workspace)

        // Act
        let plan = await SongExporter.plan(.chosen(song), options: Fixture.options(.aac))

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

    /// A new cover its disk won't give can't go on the mixes made before
    /// it either: the sheet never promises it, and says why, with what to
    /// do, as the disk may only be disconnected.
    @Test func aNewCoverThatCantBeReadIsPromisedToNoMix() async throws {
        // Arrange: every mix made an hour before a new cover, unreadable
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (song, mixes) = try await ExportRetagTests.newArtwork(after: .aac, in: workspace)
        let cover = try #require(song.coverArt?.url)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0], ofItemAtPath: cover.path(percentEncoded: false))

        // Act
        let plan = await SongExporter.plan(.chosen(song), options: Fixture.options(.aac))

        // Assert
        #expect(plan.filesGivenArtwork == 0)
        #expect(
            plan.sentence.hasSuffix(
                "Morning Tone's new artwork couldn't be read from your library's disk, so it "
                    + "can't go on the \(mixes.count) mixes made before it. Check that your "
                    + "library's disk is connected, then export again."))
    }

    /// Exported all the same, with another song, those mixes are said to
    /// lack the song's artwork, as mixes made without it are, never
    /// passed over as if every mix were as it should be.
    @Test func mixesANewCoverThatIsntAPictureCantGoOnAreSaid() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let (earlier, _) = try await ExportRetagTests.newArtwork(after: .aac, in: workspace)
        let song = try Self.saving(Data("not a picture".utf8), for: earlier, in: workspace)

        // Act
        let made = try await SongExporter(
            options: Fixture.options(.aac), trashItem: workspace.trash.trash
        ).export(song)

        // Assert
        #expect(made.givenArtwork.isEmpty)
        #expect(made.coverLeftOut == .notAPicture)
    }
}

import Audio
import Foundation
import Library
import Pipeline
import Testing

/// What an export says it will make before it begins: how many mixes,
/// what they are, and where they go.
struct ExportPlanTests {
    /// The mixes, in plain words, those slowed first.
    private static let mixes =
        "no guitar, guitar quiet, guitar left with the band right, guitar only, drums and bass, "
        + "guitar and drums, drums only, and vocals only"

    /// A song named `name` in `workspace`'s library, with `mixesMade` of
    /// its practice mixes already exported.
    private static func song(
        _ name: String, in workspace: Workspace, mixesMade: Int = 0
    ) throws -> Song {
        let folder = workspace.library.folder.appending(path: name, directoryHint: .isDirectory)
        let mixes = folder.appending(path: "mixes")
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        let variants = ExportVariant.all(transpose: Semitones(0), speeds: [0.75])
        for variant in variants.prefix(mixesMade) {
            let file = variant.fileName(
                song: name, tempo: nil, fileExtension: AudioFileFormat.aac.fileExtension)
            try Data().write(to: mixes.appending(path: file))
        }
        return Song(
            name: name, relativePath: name, folder: folder, stems: nil, info: SongInfo(),
            coverArt: nil)
    }

    @Test func aSongWithNoMixesYetSaysHowManyItMakesAndWhere() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: 8 mixes, and 4 of them again at 75%
        #expect(plan.filesToMake == 12)
        #expect(
            plan.sentence
                == "Makes 12 mixes of Harbor Road: \(Self.mixes); the first four also at 75% "
                + "speed. They go in “mixes” in the song's folder in your library.")
    }

    @Test func mixesAlreadyMadeAreKeptAndSaidSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace, mixesMade: 2)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(plan.filesToMake == 10)
        #expect(plan.sentence.contains("Keeps the 2 already made."))
    }

    @Test func mixesMadeAgainAreCountedAgain() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace, mixesMade: 2)
        var options = SongExporter.Options()
        options.replacesExisting = true

        // Act
        let plan = await SongExporter.plan(.chosen(song), in: workspace.library, options: options)

        // Assert
        #expect(plan.filesToMake == 12)
        #expect(!plan.sentence.contains("Keeps"))
    }

    @Test func everyMixMadeAlreadySaysHowToMakeThemAgain() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace, mixesMade: 12)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: and Export has nothing to do
        #expect(
            plan.sentence
                == "Every mix of Harbor Road is already made. To make them again, turn on "
                + "“Make mixes again that already exist”.")
        #expect(plan.makesNothing)
    }

    @Test func everySongIsCountedTogether() async throws {
        // Arrange: no copies at 75%
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone"].map { try Self.song($0, in: workspace) }
        var options = SongExporter.Options()
        options.slowerSpeeds = []

        // Act
        let plan = await SongExporter.plan(.every(songs), in: workspace.library, options: options)

        // Assert
        #expect(
            plan.sentence
                == "Makes 16 mixes of your 2 songs: \(Self.mixes). Each song's mixes go in "
                + "“mixes” in its folder in your library.")
    }

    @Test func everySongSaysSongsThatCantPlayAreLeftOut() async throws {
        // Arrange: a third song can't play
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone"].map { try Self.song($0, in: workspace) }

        // Act
        let plan = await SongExporter.plan(
            .every(songs, cantPlay: 1), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(plan.sentence.hasPrefix("Makes 24 mixes of your 2 songs that can play: "))
    }

    @Test func aSongNotInStandardTuningAddsMixesInStandardTuning() async throws {
        // Arrange: recorded a half step down
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        try SongTuning(tuning: .halfStepDown).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: the 12, then all but drums only again, 11, in standard tuning
        #expect(plan.filesToMake == 23)
        #expect(
            plan.sentence
                == "Makes 23 mixes of Harbor Road: \(Self.mixes); the first four also at 75% "
                + "speed. The song is in E♭ standard (half step down), so every mix except "
                + "drums only is also made for a guitar in standard tuning without a capo. They "
                + "go in “mixes” in the song's folder in your library.")
    }

    /// Played with a capo, a song is in standard tuning all along: its
    /// copies are for a guitar without one, and say so.
    @Test func aSongPlayedWithACapoAddsMixesForAGuitarWithoutOne() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        try SongTuning(recordedCapo: 2).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: the reason, and the bracket its copies' names carry
        #expect(
            plan.sentence.contains(
                " The band's capo is at fret 2, so every mix except drums only is also made for "
                    + "a guitar in standard tuning without a capo. "))
        #expect(
            plan.fileNames?.hasSuffix(
                " Semitones in brackets, as in “[-2 semitones]”, mean the mix moved that far, "
                    + "for a guitar in standard tuning without a capo.") == true)
    }

    @Test func songsNotInStandardTuningAreCountedAmongEverySong() async throws {
        // Arrange: one of two songs played with a capo
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone"].map { try Self.song($0, in: workspace) }
        try SongTuning(recordedCapo: 2).save(to: songs[0].folder)

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.sentence.contains(
                "For the song recorded in another tuning or with a capo, every mix except drums "
                    + "only is also made for a guitar in standard tuning without a capo."))
    }

    @Test func aSongWhoseMixesCantBeReadIsSaidNotCounted() async throws {
        // Arrange: a file stands where its mixes folder would be
        let workspace = try Workspace()
        defer { workspace.remove() }
        let readable = try Self.song("Harbor Road", in: workspace)
        let folder = workspace.library.folder.appending(path: "Morning Tone")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "mixes"))
        let unreadable = Song(
            name: "Morning Tone", relativePath: "Morning Tone", folder: folder, stems: nil,
            info: SongInfo(), coverArt: nil)

        // Act
        let plan = await SongExporter.plan(
            .every([readable, unreadable]), in: workspace.library,
            options: SongExporter.Options())

        // Assert
        #expect(plan.filesToMake == 12)
        #expect(
            plan.sentence.hasSuffix(
                " 1 song's files couldn't be read, so its mixes aren't counted."))
    }

    @Test func theFilesNamesAreSaidInPlainWords() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.fileNames
                == "In the files' names, “-12dB” means the guitar turned well down, still there "
                + "to play over. “split - guitar L, band R” means the guitar in the left speaker "
                + "and the band in the right, so the balance control fades the guitar in and "
                + "out. “@75%” means at 75% speed.")
    }

    @Test func theFilesNamesSayNoSpeedWithNoSlowerCopies() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        var options = SongExporter.Options()
        options.slowerSpeeds = []

        // Act
        let plan = await SongExporter.plan(.chosen(song), in: workspace.library, options: options)

        // Assert
        #expect(plan.fileNames?.contains("@") == false)
        #expect(plan.fileNames?.hasSuffix("fades the guitar in and out.") == true)
    }

    @Test func theFilesNamesOfASongNotInStandardTuningSayItsBrackets() async throws {
        // Arrange: recorded a half step down
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Self.song("Harbor Road", in: workspace)
        try SongTuning(tuning: .halfStepDown).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.fileNames?.hasSuffix(
                " “@75%” means at 75% speed. Semitones in brackets, as in “[+1 semitone]”, mean "
                    + "the mix moved that far, for a guitar in standard tuning without a capo.")
                == true)
    }

    @Test func noSongsToExportSaysToImportOne() async {
        // Arrange
        let library = LibraryLocation(
            folder: URL(filePath: "/nowhere", directoryHint: .isDirectory))

        // Act
        let plan = await SongExporter.plan(
            .every([]), in: library, options: SongExporter.Options())

        // Assert: and no files to name
        #expect(plan.sentence == "There are no songs to export yet. Import a song first.")
        #expect(plan.makesNothing)
        #expect(plan.fileNames == nil)
    }

    @Test func noSongThatCanPlaySaysToImportOneAgain() async {
        // Arrange
        let library = LibraryLocation(
            folder: URL(filePath: "/nowhere", directoryHint: .isDirectory))

        // Act
        let plan = await SongExporter.plan(
            .every([], cantPlay: 2), in: library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.sentence
                == "No song can play yet, so there's nothing to export. Import a song, or import "
                + "one again whose separated tracks are missing.")
    }
}

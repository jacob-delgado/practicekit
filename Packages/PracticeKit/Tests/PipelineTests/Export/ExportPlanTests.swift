import Audio
import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Songs for the export's plan to count, and what it says of them.
enum ExportFixtures {
    /// "A = 440 Hz", held together on a line.
    static let a440 = "A\u{00A0}=\u{00A0}440\u{00A0}Hz"

    /// A song named `name` in `workspace`'s library, with `mixesMade` of
    /// its practice mixes already exported.
    static func song(
        _ name: String, in workspace: Workspace, mixesMade: Int = 0, tuningOffset: Double? = nil
    ) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        let mixes = folder.appending(path: "mixes")
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        let variants = ExportVariant.all(transpose: Semitones(0), speeds: [0.75])
        for variant in variants.prefix(mixesMade) {
            let file = variant.fileName(
                title: name, tempo: nil, fileExtension: AudioFileFormat.aac.fileExtension)
            try Data().write(to: mixes.appending(path: file))
        }
        return Song(
            id: id, folder: folder, stems: nil,
            info: SongInfo(tuningOffset: tuningOffset.map(Semitones.init), title: name),
            coverArt: nil)
    }
}

/// What an export says it will make before it begins: how many mixes,
/// what they are, and where they go.
struct ExportPlanTests {
    /// The mixes, in plain words, those slowed first.
    private static let mixes =
        "no guitar, guitar quiet, guitar left with the band right, guitar only, drums and bass, "
        + "guitar and drums, drums only, and vocals only"

    /// Each song's mixes are counted on their own, so an export can
    /// take a failed song's unmade mixes off the whole.
    @Test func eachSongsMixesToMakeAreCountedOnTheirOwn() async throws {
        // Arrange: 8 mixes made, and none
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = [
            try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 8),
            try ExportFixtures.song("Night Drive", in: workspace),
        ]
        let options = SongExporter.Options()
        let every = ExportVariant.all(transpose: Semitones(0), speeds: options.slowerSpeeds).count

        // Act
        let plan = await SongExporter.plan(.every(songs), in: workspace.library, options: options)

        // Assert
        #expect(plan.mixesEach == [songs[0].id: every - 8, songs[1].id: every])
    }

    @Test func aSongWithNoMixesYetSaysHowManyItMakesAndWhere() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace)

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
        let song = try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 2)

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
        let song = try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 2)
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
        let song = try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 12)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: where they are, and Export has nothing to do
        #expect(
            plan.sentence
                == "Every mix of Harbor Road is already made, in “mixes” in the song's folder in "
                + "your library. To make them again, turn on “Replace mixes already made”.")
        #expect(plan.makesNothing)
        #expect(plan.everyMixIsMade)
        #expect(plan.mixesFolder == song.folder.appending(path: "mixes"))
    }

    @Test func everySongIsCountedTogether() async throws {
        // Arrange: no copies at 75%
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone"].map {
            try ExportFixtures.song($0, in: workspace)
        }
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
        let songs = try ["Harbor Road", "Morning Tone"].map {
            try ExportFixtures.song($0, in: workspace)
        }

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
        let song = try ExportFixtures.song("Harbor Road", in: workspace)
        try SongTuning(tuning: .halfStepDown).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: the 12, then all but drums only again, 11, in standard
        // tuning, said apart
        #expect(plan.filesToMake == 23)
        #expect(
            plan.sentence
                == "Makes 23 mixes of Harbor Road: \(Self.mixes); the first four also at 75% "
                + "speed. They go in “mixes” in the song's folder in your library.")
        #expect(
            plan.notices(tunerAt: 440) == [
                "Harbor Road is in E♭ standard (half step down), so every mix except drums only "
                    + "is also made for a guitar in standard tuning without a capo."
            ])
    }

    /// Played with a capo, a song is in standard tuning all along: its
    /// copies are for a guitar without one, and say so.
    @Test func aSongPlayedWithACapoAddsMixesForAGuitarWithoutOne() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace)
        try SongTuning(recordedCapo: 2).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: the reason, and the bracket its copies' names carry, a
        // semitone a fret
        #expect(
            plan.notices(tunerAt: 440) == [
                "In Harbor Road, the band's capo is at fret 2, so every mix except drums only is "
                    + "also made for a guitar in standard tuning without a capo."
            ])
        #expect(
            plan.fileNames.last
                == "“[-2 semitones]” means the mix was moved down 2 semitones (2 frets), for a "
                + "guitar in standard tuning without a capo.")
    }

    @Test func songsNotInStandardTuningAreCountedAmongEverySong() async throws {
        // Arrange: one of two songs played with a capo
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone"].map {
            try ExportFixtures.song($0, in: workspace)
        }
        try SongTuning(recordedCapo: 2).save(to: songs[0].folder)

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert: the one song named, with why
        #expect(
            plan.notices(tunerAt: 440) == [
                "In Harbor Road, the band's capo is at fret 2, so every mix of it except drums "
                    + "only is also made for a guitar in standard tuning without a capo."
            ])
    }

    @Test func songsNotInStandardTuningAreNamed() async throws {
        // Arrange: two of three songs played with a capo
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Morning Tone", "Night Drive"].map {
            try ExportFixtures.song($0, in: workspace)
        }
        try SongTuning(recordedCapo: 2).save(to: songs[0].folder)
        try SongTuning(recordedCapo: 3).save(to: songs[2].folder)

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.notices(tunerAt: 440) == [
                "Harbor Road and Night Drive were recorded in another tuning or with a capo, so "
                    + "every mix of them except drums only is also made for a guitar in standard "
                    + "tuning without a capo."
            ])
    }

    @Test func aSongWhoseMixesCantBeReadIsSaidNotCounted() async throws {
        // Arrange: a file stands where its mixes folder would be
        let workspace = try Workspace()
        defer { workspace.remove() }
        let readable = try ExportFixtures.song("Harbor Road", in: workspace)
        let id = SongID()
        let folder = workspace.library.folder.appending(path: "Songs/\(id.folderName)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data().write(to: folder.appending(path: "mixes"))
        let unreadable = Song(
            id: id, folder: folder, stems: nil, info: SongInfo(title: "Morning Tone"),
            coverArt: nil)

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
        let song = try ExportFixtures.song("Harbor Road", in: workspace)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: the guitar's track as the mixer names it, and a slower
        // copy in its key, as a tape's wouldn't be
        #expect(
            plan.fileNames == [
                "“Guitar” in these names means the Guitar & Other track, so keys, horns, strings "
                    + "and anything else that isn't drums, bass or vocals come and go with the "
                    + "guitar.",
                "“-12dB” means the guitar turned well down, still there to play over.",
                "“split - guitar L, band R” means the guitar in the left ear or speaker and the "
                    + "band in the right, so the balance control fades the guitar in and out.",
                "“@75%” means at 75% speed, in the same key.",
            ])
    }

    @Test func theFilesNamesSayNoSpeedWithNoSlowerCopies() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace)
        var options = SongExporter.Options()
        options.slowerSpeeds = []

        // Act
        let plan = await SongExporter.plan(.chosen(song), in: workspace.library, options: options)

        // Assert
        #expect(!plan.fileNames.contains { $0.contains("@") })
        #expect(plan.fileNames.last?.hasSuffix("fades the guitar in and out.") == true)
    }

    @Test func theFilesNamesOfASongNotInStandardTuningSayItsBrackets() async throws {
        // Arrange: recorded a half step down
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace)
        try SongTuning(tuning: .halfStepDown).save(to: song.folder)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.fileNames.suffix(2) == [
                "“@75%” means at 75% speed, in the same key.",
                "“[+1 semitone]” means the mix was moved up a semitone (one fret), for a guitar "
                    + "in standard tuning without a capo.",
            ])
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
        #expect(plan.fileNames.isEmpty)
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

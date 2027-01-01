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
        _ name: String, in workspace: Workspace, mixesMade: Int = 0, tuningOffset: Double? = nil,
        tuning: SongTuning = SongTuning()
    ) throws -> Song {
        let id = SongID()
        let folder = SongFolder.folder(of: id, in: workspace.library)
        let mixes = folder.appending(path: "mixes")
        try FileManager.default.createDirectory(at: mixes, withIntermediateDirectories: true)
        let variants = ExportVariant.all(transpose: Semitones(0), speeds: [0.75])
        for variant in variants.prefix(mixesMade) {
            let file = variant.fileName(
                title: name, tempo: SongTempo(), fileExtension: AudioFileFormat.aac.fileExtension)
            try Data().write(to: mixes.appending(path: file))
        }
        return Song.untracked(
            id, in: folder, titled: name, tuningOffset: tuningOffset, tuning: tuning)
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
        let plan = await SongExporter.plan(.every(songs), options: options)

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
            .chosen(song), options: SongExporter.Options())

        // Assert: 8 mixes, and 4 of them again at 75%
        #expect(plan.filesToMake == 12)
        #expect(
            plan.sentence
                == "Makes 12 mixes of Harbor Road: \(Self.mixes); the first four also at 75% "
                + "speed. They go in the song's “mixes” folder in your library.")
    }

    @Test func mixesAlreadyMadeAreKeptAndSaidSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace, mixesMade: 2)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), options: SongExporter.Options())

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
        let plan = await SongExporter.plan(.chosen(song), options: options)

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
            .chosen(song), options: SongExporter.Options())

        // Assert: where they are, and Export has nothing to do
        #expect(
            plan.sentence
                == "Every mix of Harbor Road is already made, in the song's “mixes” folder in "
                + "your library. To make them again, turn on “Replace mixes already made”.")
        #expect(plan.makesNothing)
        #expect(plan.everyMixIsMade)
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
        let plan = await SongExporter.plan(.every(songs), options: options)

        // Assert
        #expect(
            plan.sentence
                == "Makes 16 mixes of your 2 songs: \(Self.mixes). They go in each song's "
                + "“mixes” folder in your library.")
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
            .every(songs, cantPlay: 1), options: SongExporter.Options())

        // Assert
        #expect(plan.sentence.hasPrefix("Makes 24 mixes of your 2 songs that can play: "))
    }

    @Test func aSongNotInStandardTuningAddsMixesInStandardTuning() async throws {
        // Arrange: recorded a half step down
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song(
            "Harbor Road", in: workspace, tuning: SongTuning(tuning: .halfStepDown))

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), options: SongExporter.Options())

        // Assert: the 12, then all but drums only again, 11, in standard
        // tuning, said apart
        #expect(plan.filesToMake == 23)
        #expect(
            plan.sentence
                == "Makes 23 mixes of Harbor Road: \(Self.mixes); the first four also at 75% "
                + "speed. They go in the song's “mixes” folder in your library.")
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
        let song = try ExportFixtures.song(
            "Harbor Road", in: workspace, tuning: SongTuning(recordedCapo: 2))

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), options: SongExporter.Options())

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
        let songs = try [("Harbor Road", 2), ("Morning Tone", 0)].map {
            try ExportFixtures.song($0.0, in: workspace, tuning: SongTuning(recordedCapo: $0.1))
        }

        // Act
        let plan = await SongExporter.plan(
            .every(songs), options: SongExporter.Options())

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
        let songs = try [("Harbor Road", 2), ("Morning Tone", 0), ("Night Drive", 3)].map {
            try ExportFixtures.song($0.0, in: workspace, tuning: SongTuning(recordedCapo: $0.1))
        }

        // Act
        let plan = await SongExporter.plan(
            .every(songs), options: SongExporter.Options())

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
        let unreadable = Song.untracked(id, in: folder, titled: "Morning Tone")

        // Act
        let plan = await SongExporter.plan(
            .every([readable, unreadable]), options: SongExporter.Options())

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
            .chosen(song), options: SongExporter.Options())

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
        let plan = await SongExporter.plan(.chosen(song), options: options)

        // Assert
        #expect(!plan.fileNames.contains { $0.contains("@") })
        #expect(plan.fileNames.last?.hasSuffix("fades the guitar in and out.") == true)
    }

    @Test func theFilesNamesOfASongNotInStandardTuningSayItsBrackets() async throws {
        // Arrange: recorded a half step down
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song(
            "Harbor Road", in: workspace, tuning: SongTuning(tuning: .halfStepDown))

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), options: SongExporter.Options())

        // Assert
        #expect(
            plan.fileNames.suffix(2) == [
                "“@75%” means at 75% speed, in the same key.",
                "“[+1 semitone]” means the mix was moved up a semitone (one fret), for a guitar "
                    + "in standard tuning without a capo.",
            ])
    }

    @Test func noSongsToExportSaysToImportOne() async {
        // Act
        let plan = await SongExporter.plan(
            .every([]), options: SongExporter.Options())

        // Assert: and no files to name
        #expect(plan.sentence == "There are no songs to export yet. Import a song first.")
        #expect(plan.makesNothing)
        #expect(plan.fileNames.isEmpty)
    }

    @Test func noSongThatCanPlaySaysToImportOneAgain() async {
        // Act
        let plan = await SongExporter.plan(
            .every([], cantPlay: 2), options: SongExporter.Options())

        // Assert
        #expect(
            plan.sentence
                == "No song can play yet, so there's nothing to export. Import a song, or import "
                + "one again whose separated tracks are missing.")
    }
}

/// The sheet's sentence on the mixes it renames: what each was named,
/// the tempo they show now, and, for a tempo found and not confirmed,
/// that it is estimated and where to check it.
extension ExportPlanTests {
    struct Renaming: Sendable, CustomTestStringConvertible {
        let songs: ExportPlan.Songs
        let renamed: Int
        var untimed = 0
        var byRounding = 0
        var slowed: Double?
        let said: String

        var testDescription: String { said }
    }

    private static func song(_ name: String, at tempo: SongTempo) -> Song {
        Song(
            id: SongID(), folder: URL(filePath: "/Songs/\(name)"), stems: nil,
            facts: SongFacts(title: name, recordingSeconds: 2, stemsID: UUID(), tempo: tempo))
    }

    private static let confirmed = song("Morning Tone", at: SongTempo(confirmedBPM: 76))
    private static let alsoConfirmed = song("Evening Tone", at: SongTempo(confirmedBPM: 92))
    private static let estimated = song("Night Drive", at: SongTempo(foundBPM: 92))
    private static let alsoEstimated = song("Harbor Road", at: SongTempo(foundBPM: 118))

    static let renamingSaid = [
        Renaming(
            songs: .chosen(confirmed), renamed: 12, untimed: 4, slowed: 0.75,
            said: "Renames 12 mixes to show the song's tempo, 76 BPM (57 at 75% speed): 8 named "
                + "with an old tempo and 4 named without one. Their sound doesn't change."),
        Renaming(
            songs: .chosen(confirmed), renamed: 8,
            said: "Renames 8 mixes named with an old tempo to show the song's tempo, 76 BPM. "
                + "Their sound doesn't change."),
        Renaming(
            songs: .chosen(confirmed), renamed: 1, untimed: 1,
            said: "Renames 1 mix named without a tempo to show the song's tempo, 76 BPM. Its "
                + "sound doesn't change."),
        Renaming(
            songs: .chosen(alsoEstimated), renamed: 4, byRounding: 4, slowed: 0.75,
            said: "Renames 4 mixes an earlier version named with their tempo rounded another way "
                + "to show the song's estimated tempo, about 118 BPM (about 89 at 75% speed). "
                + "Their sound doesn't change."),
        Renaming(
            songs: .chosen(estimated), renamed: 4, untimed: 4,
            said: "Renames 4 mixes named without a tempo to show the song's estimated tempo, "
                + "about 92 BPM. Their sound doesn't change."),
        Renaming(
            songs: .every([confirmed, alsoConfirmed]), renamed: 12, untimed: 4, byRounding: 2,
            slowed: 0.75,
            said: "Renames 12 mixes to show their song's tempo: 6 named with an old tempo, 4 "
                + "named without one, and 2 an earlier version named with their tempo rounded "
                + "another way. Their sound doesn't change."),
        Renaming(
            songs: .every([confirmed, estimated]), renamed: 12,
            said: "Renames 12 mixes named with an old tempo to show their song's tempo. Their "
                + "sound doesn't change."),
    ]

    /// Mixes renamed are said by what they were named, with an old tempo,
    /// without one, or by an earlier version's rounding, and the tempo
    /// they show now: the song's, and at its slower speed where slowed
    /// mixes are among them, or their song's for many; one found and not
    /// confirmed said as estimated.
    @Test(arguments: renamingSaid)
    func theRenamingSaysWhatEachWasNamedAndTheTempoItShows(_ renaming: Renaming) {
        // Act
        let plan = ExportPlan(
            songs: renaming.songs, slowerSpeeds: [0.75], toMake: 0, kept: 12,
            renamed: renaming.renamed, renamedUntimed: renaming.untimed,
            renamedByRounding: renaming.byRounding, slowestRenamed: renaming.slowed)

        // Assert
        #expect(plan.sentence.contains(renaming.said), "\(plan.sentence)")
    }

    /// Every mix made, what Export does to some of them is a paragraph of
    /// its own, after what's made and how to make it all again, so
    /// neither reads as what Replace does.
    @Test(arguments: [(12, 0), (0, 12)])
    func whatExportDoesToSomeIsAParagraphOfItsOwn(renamed: Int, givenArtwork: Int) {
        // Act
        let plan = ExportPlan(
            songs: .chosen(Self.confirmed), slowerSpeeds: [0.75], toMake: 0, kept: 12,
            renamed: renamed, givenArtwork: givenArtwork)

        // Assert
        let paragraphs = plan.sentence.components(separatedBy: "\n\n")
        #expect(
            paragraphs.first
                == "Every mix of Morning Tone is already made, in the song's “mixes” folder in "
                + "your library. To make every mix again, turn on “Replace mixes already made”.")
        #expect(paragraphs.count == 2, "\(plan.sentence)")
        #expect(paragraphs.last?.hasSuffix(" doesn't change.") == true, "\(plan.sentence)")
    }

    struct Estimate: Sendable, CustomTestStringConvertible {
        let songs: ExportPlan.Songs
        var toMake = 12
        var renamed = 0
        var check = ExportPlan.TempoCheck.songMenu
        let said: String?

        var testDescription: String { said ?? "nothing" }
    }

    static let estimatesSaid = [
        Estimate(
            songs: .chosen(estimated), check: .checkTempoButton,
            said: "Night Drive's tempo, about 92 BPM, is estimated, and its mixes' names give "
                + "it: choose Check Tempo… to check it first."),
        Estimate(
            songs: .chosen(estimated), toMake: 0, renamed: 4,
            said: "Night Drive's tempo, about 92 BPM, is estimated, and its mixes' names give "
                + "it: to check it first, choose Cancel, then Song › Song Tempo… (⌥⌘B)."),
        Estimate(
            songs: .every([confirmed, estimated]),
            said: "Night Drive's tempo, about 92 BPM, is estimated, and its mixes' names give "
                + "it: to check it first, choose Cancel, choose Night Drive in the sidebar, then "
                + "Song › Song Tempo… (⌥⌘B)."),
        Estimate(
            songs: .every([estimated, confirmed, alsoEstimated]),
            said: "Night Drive and Harbor Road have estimated tempos, which their mixes' names "
                + "give: to check them first, choose Cancel, choose each in the sidebar, then "
                + "Song › Song Tempo… (⌥⌘B)."),
        Estimate(songs: .chosen(confirmed), said: nil),
        Estimate(songs: .chosen(estimated), toMake: 0, said: nil),
    ]

    /// A song whose tempo was found, not confirmed, is said to be
    /// estimated wherever its mixes' names will give it, made or renamed,
    /// with how to check it first: Check Tempo… where the sheet offers it,
    /// else the Song menu; never for a confirmed tempo, or mixes only kept.
    @Test(arguments: estimatesSaid)
    func anEstimatedTempoInTheNamesIsSaidWithHowToCheckIt(_ estimate: Estimate) {
        // Act
        let plan = ExportPlan(
            songs: estimate.songs, slowerSpeeds: [0.75], toMake: estimate.toMake, kept: 12,
            renamed: estimate.renamed)

        // Assert
        let notices = plan.notices(tunerAt: 440, checkingTempo: estimate.check)
        #expect(notices.filter { $0.contains("estimated") } == [estimate.said].compactMap(\.self))
        #expect(!plan.sentence.contains("Song Tempo"), "said once, as a notice")
    }

    struct TempoNamed: Sendable {
        let tempo: SongTempo
        let speeds: [Double]
        let said: [String]
    }

    static let tempoNamed: [TempoNamed] = [
        TempoNamed(
            tempo: SongTempo(confirmedBPM: 92), speeds: [0.75],
            said: [
                "“69 BPM” is the mix's own tempo, at its speed: the 75% mixes of a 92 BPM song "
                    + "say 69 BPM."
            ]),
        TempoNamed(
            tempo: SongTempo(confirmedBPM: 92), speeds: [],
            said: ["“92 BPM” is the song's tempo."]),
        TempoNamed(
            tempo: SongTempo(foundBPM: 92), speeds: [],
            said: [
                "“92 BPM” is the song's tempo.",
                "The BPM in a name is an estimate until you confirm the song's tempo in Song › "
                    + "Song Tempo… (⌥⌘B).",
            ]),
        TempoNamed(tempo: SongTempo(), speeds: [0.75], said: []),
    ]

    /// What the files' names say of a tempo: the mix's own, at its
    /// speed, and that one not confirmed is an estimate.
    @Test(arguments: tempoNamed)
    func theFilesNamesSayWhatTheirTempoIs(_ named: TempoNamed) {
        // Act
        let plan = ExportPlan(
            songs: .chosen(Self.song("Morning Tone", at: named.tempo)),
            slowerSpeeds: named.speeds, toMake: 12)

        // Assert
        #expect(plan.fileNames.filter { $0.contains("BPM") } == named.said)
    }
}

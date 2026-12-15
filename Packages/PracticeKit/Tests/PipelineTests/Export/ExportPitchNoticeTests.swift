import Audio
import Foundation
import Library
import Pipeline
import Testing

/// What an export says of a recording off A = 440 Hz: its mixes put in
/// tune with it for other players, each on a line of its own.
struct ExportPitchNoticeTests {
    /// A recording off A = 440 Hz has its mixes put in tune with it, for
    /// other players, and the sheet says so on a line of its own: the
    /// files aren't at the record's pitch.
    @Test func aSongRecordedOffPitchSaysItsMixesArePutInTune() async throws {
        // Arrange: 18 cents flat
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace, tuningOffset: -0.18)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert: apart from what the mixes are
        #expect(
            plan.notices(tunerAt: 440) == [
                "Harbor Road was recorded 18 cents flat. Its mixes are put in tune with "
                    + "\(ExportFixtures.a440), to match a guitar tuned with a tuner."
            ])
        #expect(!plan.sentence.contains("440"))
    }

    /// Mixes go to other players at A = 440 Hz whatever this Mac's tuner
    /// is set to, and the sheet says so when it is set to another A.
    @Test func aTunerSetToAnotherPitchIsSaidToLeaveTheMixesAtA440() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.notices(tunerAt: 442) == [
                "Your tuner is set to A\u{00A0}=\u{00A0}442\u{00A0}Hz; mixes for other players "
                    + "stay at 440."
            ])
        #expect(plan.notices(tunerAt: 440).isEmpty)
    }

    /// A song with no mix to make isn't said to have its mixes put in
    /// tune: there are none.
    @Test func aSongWithEveryMixMadeIsntSaidToBePutInTune() async throws {
        // Arrange: two songs 18 cents flat, every mix of the first made
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = [
            try ExportFixtures.song(
                "Harbor Road", in: workspace, mixesMade: 12, tuningOffset: -0.18),
            try ExportFixtures.song("Night Drive", in: workspace, tuningOffset: -0.18),
        ]

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.notices(tunerAt: 440) == [
                "Night Drive was recorded 18 cents flat. Its mixes are put in tune with "
                    + "\(ExportFixtures.a440), to match a guitar tuned with a tuner."
            ])
    }

    /// Exports before this one left a recording less than 10 cents off
    /// at its pitch: its mixes kept may be, and Replace makes them in
    /// tune.
    @Test func mixesKeptOfASongSlightlyOffMayBeAtItsPitch() async throws {
        // Arrange: 7 cents flat, 2 mixes made
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song(
            "Harbor Road", in: workspace, mixesMade: 2, tuningOffset: -0.07)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.notices(tunerAt: 440).last
                == "Harbor Road's mixes already made may be at the recording's pitch. Turn on "
                + "“Replace mixes already made” to make them in tune.")
    }

    @Test func songsRecordedOffPitchAreCountedAmongEverySong() async throws {
        // Arrange: two of three off pitch, one within what a tuner calls
        // in tune
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try [("Harbor Road", -0.18), ("Morning Tone", 0.12), ("Night Drive", 0.02)]
            .map { try ExportFixtures.song($0.0, in: workspace, tuningOffset: $0.1) }

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert: those named
        #expect(
            plan.notices(tunerAt: 440) == [
                "Harbor Road and Morning Tone were recorded a little off \(ExportFixtures.a440). Their "
                    + "mixes are put in tune with it, to match a guitar tuned with a tuner."
            ])
    }

    /// Past three songs, the rest are counted, so the line stays short.
    @Test func songsRecordedOffPitchPastThreeAreCounted() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["A", "B", "C", "D", "E"].map {
            try ExportFixtures.song("Song \($0)", in: workspace, tuningOffset: -0.18)
        }

        // Act
        let plan = await SongExporter.plan(
            .every(songs), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(
            plan.notices(tunerAt: 440).first?.hasPrefix(
                "Song A, Song B, Song C, and 2 more were recorded a little off") == true)
    }

    @Test func aSongInTuneSaysNothingOfPitch() async throws {
        // Arrange: 2 cents sharp, in tune to a tuner
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try ExportFixtures.song("Harbor Road", in: workspace, tuningOffset: 0.02)

        // Act
        let plan = await SongExporter.plan(
            .chosen(song), in: workspace.library, options: SongExporter.Options())

        // Assert
        #expect(!plan.sentence.contains("440"))
    }
}

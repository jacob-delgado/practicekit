import Foundation
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// A many-song export's mixes copied out of the library into one folder
/// the person chooses, to send on: each song's in a folder named for it.
@MainActor
struct MixesCopyTests {
    private typealias Fixture = MixesCopyFixture

    @Test func eachSongsMixesAreCopiedIntoAFolderNamedForIt() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert: each mix, byte for byte, and Finder shown the songs'
        let report = try Fixture.copied(runner)
        for song in songs {
            let mixes = SongFolder.mixes(in: song.folder)
            let copies = chosen.appending(path: song.name)
            #expect(try Fixture.names(in: copies) == Fixture.names(in: mixes))
            for name in try Fixture.names(in: mixes) {
                #expect(
                    try Data(contentsOf: copies.appending(path: name))
                        == Data(contentsOf: mixes.appending(path: name)))
            }
        }
        #expect(
            report.folders
                == songs.map { chosen.appending(path: $0.name, directoryHint: .isDirectory) })
        #expect(report.summary == "Copied \(2 * Fixture.mixesEach) mixes into “Practice Mixes”.")
        #expect(report.problems.isEmpty)
    }

    /// Each song's folder is its title made a folder's name, numbered as
    /// the Finder numbers a copy where an earlier song of the copy has it,
    /// whatever its case, as a Mac's disk doesn't tell them apart.
    @Test(arguments: [
        (["Intro", "Intro"], ["Intro", "Intro 2"]),
        (["Intro", "intro"], ["Intro", "intro 2"]),
        (["AC/DC: Live", "...Hidden"], ["AC-DC- Live", "Hidden"]),
    ])
    func songsTitledAlikeGoInNumberedFolders(titles: [String], folders: [String]) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try titles.map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        #expect(try Fixture.names(in: chosen) == folders.sorted())
        #expect(
            try Fixture.copied(runner).folders
                == folders.map { chosen.appending(path: $0, directoryHint: .isDirectory) })
    }

    /// A folder that can't be written in is said with what to do: the
    /// one chosen at once, as no song's mixes can go there; one song's
    /// there, and the rest still go.
    @Test(arguments: [
        (
            "Practice Mixes", 0,
            "Mixes can't be copied into “Practice Mixes”, as it can't be changed. Click Copy "
                + "Mixes To… and choose another folder.",
            "No mixes were copied."
        ),
        (
            "Practice Mixes/Night Drive", 2,
            "The mixes of Night Drive couldn't be copied, as its folder in “Practice Mixes” "
                + "can't be changed. Unlock it in Finder, or click Copy Mixes To… and choose "
                + "another folder.",
            "Copied \(2 * MixesCopyFixture.mixesEach) of \(3 * MixesCopyFixture.mixesEach) mixes "
                + "into “Practice Mixes”."
        ),
    ])
    func aFolderThatCantBeWrittenInIsSaidWithWhatToDo(
        locked: String, songsCopied: Int, problem: String, summary: String
    ) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive", "Low Tide"].map {
            try Fixture.song($0, in: workspace)
        }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        let lockedFolder = workspace.url.appending(path: locked)
        try FileManager.default.createDirectory(
            at: lockedFolder, withIntermediateDirectories: true)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o555], ofItemAtPath: lockedFolder.path(percentEncoded: false))
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755],
                    ofItemAtPath: lockedFolder.path(percentEncoded: false))
            } catch {
                Issue.record("The locked folder couldn't be unlocked: \(error)")
            }
        }

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        let report = try Fixture.copied(runner)
        #expect(report.problems == [problem])
        #expect(report.summary == summary)
        #expect(report.folders.count == songsCopied)
    }

    /// A song whose mixes folder can't be read is said, and the rest are
    /// still copied.
    @Test func aSongWhoseMixesCantBeReadIsSaidAndTheRestCopied() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        let unreadable = SongFolder.mixes(in: songs[0].folder).path(percentEncoded: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: unreadable)
        defer {
            do {
                try FileManager.default.setAttributes(
                    [.posixPermissions: 0o755], ofItemAtPath: unreadable)
            } catch {
                Issue.record("The mixes folder couldn't be unlocked: \(error)")
            }
        }

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        let report = try Fixture.copied(runner)
        #expect(
            report.problems == [
                "Harbor Road's mixes folder couldn't be read, so its mixes weren't copied. Check "
                    + "that your library's folder opens in Finder (Settings › Library › Show in "
                    + "Finder). If it's on an external drive, check that the drive is connected. "
                    + "Then click Copy Mixes To… again."
            ])
        #expect(try Fixture.names(in: chosen) == ["Night Drive"])
        #expect(report.summary == "Copied \(Fixture.mixesEach) mixes into “Practice Mixes”.")
    }

    @Test func aCopyStoppedAsItBeginsCopiesNothing() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        let copy = try runner.copyMixes(into: chosen)
        try runner.stop()
        await copy.value

        // Assert
        let report = try Fixture.copied(runner)
        #expect(report.summary == "Stopped before any mixes were copied.")
        #expect(try Fixture.names(in: chosen).isEmpty)
    }

    /// Copy Mixes To… on the choices, where every mix is made: the export
    /// runs first, renaming any made at another tempo, then the copy.
    @Test func copyingFromTheChoicesExportsThenCopies() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = Fixture.runner(in: workspace)
        runner.open()
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        try await runner.copyMixes(of: songs, options: Fixture.options(), into: chosen).value

        // Assert
        #expect(try Fixture.names(in: chosen) == ["Harbor Road", "Night Drive"])
        #expect(
            try Fixture.copied(runner).summary
                == "Copied \(2 * Fixture.mixesEach) mixes into “Practice Mixes”.")
    }

    @Test func stoppedAsItExportsFromTheChoicesNothingIsCopied() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = Fixture.runner(in: workspace)
        runner.open()
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        let copy = try runner.copyMixes(of: songs, options: Fixture.options(), into: chosen)
        try runner.stop()
        await copy.value

        // Assert: the export's end, stopped, its mixes not copied
        guard case .finished(let report, .ofSongs(.notCopied)) = runner.run.mode else {
            throw MixesCopyFixture.Failure.notCopied("\(runner.run.mode)")
        }
        #expect(report.wasStopped)
        #expect(try Fixture.names(in: chosen).isEmpty)
    }

    /// A song an export was stopped before reaching isn't copied, though
    /// its folder holds mixes made before, and the end says so, with what
    /// to do.
    @Test func aSongTheExportWasStoppedBeforeIsSaidNotCopied() async throws {
        // Arrange: every song's mixes made before, then an export stopped
        // on reaching the second song
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive", "Low Tide"].map {
            try Fixture.song($0, in: workspace)
        }
        _ = try await Fixture.exported(songs, in: workspace)
        let runner = Fixture.runner(in: workspace, stoppingAt: "Night Drive")
        runner.open()
        try await runner.start(songs, options: Fixture.options()).value
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        #expect(try Fixture.names(in: chosen) == ["Harbor Road", "Night Drive"])
        #expect(
            try Fixture.copied(runner).summary
                == "Copied \(2 * Fixture.mixesEach) mixes into “Practice Mixes”. Low Tide wasn't "
                + "exported, as the export was stopped, so its mixes weren't copied. Click Export "
                + "Again, then Copy Mixes To… again.")
    }

    /// One song's export shows its mixes folder instead: there is nothing
    /// to gather.
    @Test func oneSongsExportHasNoMixesToCopy() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Fixture.song("Harbor Road", in: workspace)
        let runner = try await Fixture.exported([song], in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)

        // Act & Assert
        #expect(throws: ExportRun.Refusal.nothingToCopy) {
            try runner.copyMixes(into: chosen)
        }
        #expect(try Fixture.names(in: chosen).isEmpty)
    }
}

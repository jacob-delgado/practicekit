import Foundation
import Library
import Pipeline
import Testing

/// Copy Mixes To… into a folder of the person's never replaces what is
/// there: the same mix already there is left as it is, and any other
/// file of a mix's name kept, the mix copied beside it, as Finder's Keep
/// Both does. A song folder it made and couldn't use goes only if empty.
@MainActor
struct MixesCopyNeverReplacesTests {
    private typealias Fixture = MixesCopyFixture

    /// The first mix of `song` in the library.
    private static func firstMix(of song: Song) throws -> URL {
        let mixes = SongFolder.mixes(in: song.folder)
        let name = try #require(try Fixture.names(in: mixes).first)
        return mixes.appending(path: name)
    }

    /// `mix`'s name numbered as Finder's Keep Both numbers a copy.
    private static func numbered(_ mix: URL) -> String {
        "\(mix.deletingPathExtension().lastPathComponent) 2.\(mix.pathExtension)"
    }

    /// Copying again into the same folder leaves each mix already there,
    /// and anything else there, the person's own, alone.
    @Test func theSameMixAlreadyThereIsLeftAsItIsAndTheRestAlone() async throws {
        // Arrange: copied once, and the person's own files beside the mixes
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        try await runner.copyMixes(into: chosen).value
        let copies = chosen.appending(path: "Harbor Road")
        try Data("for the band".utf8).write(to: copies.appending(path: "Notes.txt"))
        try FileManager.default.createDirectory(
            at: chosen.appending(path: "Other Songs"), withIntermediateDirectories: true)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert: and no working file left behind
        let report = try Fixture.copied(runner)
        #expect(report.summary == "Every mix was already there in “Practice Mixes”.")
        #expect(
            report.folders
                == songs.map { chosen.appending(path: $0.name, directoryHint: .isDirectory) })
        #expect(
            try Data(contentsOf: copies.appending(path: "Notes.txt")) == Data("for the band".utf8))
        #expect(try Fixture.names(in: chosen) == ["Harbor Road", "Night Drive", "Other Songs"])
        #expect(try Fixture.names(in: copies).count == Fixture.mixesEach + 1)
        #expect(try !Fixture.names(in: copies).contains { $0.hasPrefix(".") })
    }

    /// A file the person put there under a mix's name is kept, and the
    /// mix copied beside it, numbered.
    @Test func aFileThePersonPutThereIsKeptAndTheMixCopiedBeside() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Fixture.song("Harbor Road", in: workspace)
        let other = try Fixture.song("Night Drive", in: workspace)
        let runner = try await Fixture.exported([song, other], in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        let copies = chosen.appending(path: "Harbor Road")
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        let mix = try Self.firstMix(of: song)
        try Data("for the band".utf8).write(to: copies.appending(path: mix.lastPathComponent))

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        #expect(
            try Data(contentsOf: copies.appending(path: mix.lastPathComponent))
                == Data("for the band".utf8))
        #expect(
            try Data(contentsOf: copies.appending(path: Self.numbered(mix)))
                == Data(contentsOf: mix))
        #expect(
            try Fixture.copied(runner).summary
                == "Copied \(2 * Fixture.mixesEach) mixes into “Practice Mixes”. In Harbor Road, "
                + Self.kept)
    }

    /// Copying again into a folder where a mix went in beside the
    /// person's file finds it there, numbered, and adds nothing.
    @Test func copyingAgainFindsAMixCopiedBesideAndAddsNothing() async throws {
        // Arrange: the person's file under a mix's name, and copied once
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Fixture.song("Harbor Road", in: workspace)
        let other = try Fixture.song("Night Drive", in: workspace)
        let runner = try await Fixture.exported([song, other], in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        let copies = chosen.appending(path: "Harbor Road")
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        let mix = try Self.firstMix(of: song)
        try Data("for the band".utf8).write(to: copies.appending(path: mix.lastPathComponent))
        try await runner.copyMixes(into: chosen).value
        let copiedOnce = try Fixture.names(in: copies)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        #expect(try Fixture.names(in: copies) == copiedOnce)
        #expect(
            try Fixture.copied(runner).summary
                == "Every mix was already there in “Practice Mixes”.")
    }

    /// A mix made again since it was copied is copied beside the earlier
    /// copy, which may be one the person sent on, never over it.
    @Test func aMixMadeAgainSinceIsCopiedBesideTheEarlierCopy() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try Fixture.song("Harbor Road", in: workspace)
        let other = try Fixture.song("Night Drive", in: workspace)
        let runner = try await Fixture.exported([song, other], in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        try await runner.copyMixes(into: chosen).value
        let mix = try Self.firstMix(of: song)
        let earlier = try Data(contentsOf: mix)
        try Data("made again, a little louder".utf8).write(to: mix)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        let copies = chosen.appending(path: "Harbor Road")
        #expect(try Data(contentsOf: copies.appending(path: mix.lastPathComponent)) == earlier)
        #expect(
            try Data(contentsOf: copies.appending(path: Self.numbered(mix)))
                == Data("made again, a little louder".utf8))
        #expect(
            try Fixture.copied(runner).summary
                == "Copied 1 mix into “Practice Mixes”. \(2 * Fixture.mixesEach - 1) mixes were "
                + "already there. In Harbor Road, \(Self.kept)")
    }

    /// What a copy found there, and what its end says of it.
    struct Found: Sendable {
        let copied: Int
        let alreadyThere: Int
        let keptBeside: Int
        var keptBesideIn: [String] = []
        let total: Int
        let summary: String
    }

    nonisolated private static let toSendOnlyThese: String =
        "To send only this export's mixes, click Copy Mixes To… and choose an empty folder."
    nonisolated private static let kept: String =
        "a file there already had a mix's name. It was kept, and the new mix copied beside it, "
        + "its name ending in a number. \(toSendOnlyThese)"
    nonisolated private static func keptMany(_ files: Int) -> String {
        "\(files) files there already had mixes' names. They were kept, and the new mixes "
            + "copied beside them, their names ending in a number. \(toSendOnlyThese)"
    }
    nonisolated private static let found: [Found] = [
        Found(
            copied: 4, alreadyThere: 0, keptBeside: 1, keptBesideIn: ["Harbor Road"], total: 4,
            summary: "Copied 4 mixes into “Practice Mixes”. In Harbor Road, \(kept)"),
        Found(
            copied: 4, alreadyThere: 2, keptBeside: 3,
            keptBesideIn: ["Harbor Road", "Morning Light", "Night Drive"], total: 6,
            summary:
                "Copied 4 mixes into “Practice Mixes”. 2 mixes were already there. In Harbor "
                + "Road, Morning Light, and Night Drive, \(keptMany(3))"),
        Found(
            copied: 6, alreadyThere: 0, keptBeside: 6,
            keptBesideIn: ["Harbor Road", "Morning Light", "Night Drive", "Low Tide", "Intro"],
            total: 6,
            summary:
                "Copied 6 mixes into “Practice Mixes”. In Harbor Road, Morning Light, Night "
                + "Drive, and 2 more, \(keptMany(6))"),
        Found(
            copied: 2, alreadyThere: 1, keptBeside: 0, total: 3,
            summary: "Copied 2 mixes into “Practice Mixes”. 1 mix was already there."),
        Found(
            copied: 1, alreadyThere: 1, keptBeside: 0, total: 3,
            summary: "Copied 1 of 2 mixes into “Practice Mixes”. 1 mix was already there."),
        Found(
            copied: 0, alreadyThere: 3, keptBeside: 0, total: 3,
            summary: "Every mix was already there in “Practice Mixes”."),
    ]

    /// The end says the mixes already there, and the files kept beside
    /// the mixes copied, in which song folders, up to three named.
    @Test(arguments: found)
    func whatTheCopyFoundThereIsSaidInTheEnd(_ found: Found) {
        // Arrange
        let folder = URL(filePath: "/Users/someone/Practice Mixes")

        // Act
        let report = MixesCopy.Report(
            into: folder, copied: found.copied, of: found.total, alreadyThere: found.alreadyThere,
            keptBeside: found.keptBeside, in: found.keptBesideIn)

        // Assert
        #expect(report.summary == found.summary)
    }

    /// A song folder the copy chose but couldn't make, as a link to a
    /// folder on a drive not connected has its name, is left as it was.
    @Test func anItemTheCopyCouldntMakeASongFolderOfIsLeftAsItWas() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let songs = try ["Harbor Road", "Night Drive"].map { try Fixture.song($0, in: workspace) }
        let runner = try await Fixture.exported(songs, in: workspace)
        let chosen = try Fixture.chosenFolder(in: workspace)
        let link = chosen.appending(path: "Harbor Road").path(percentEncoded: false)
        let unplugged = workspace.url.appending(path: "Gig Drive/Harbor Road")
            .path(percentEncoded: false)
        try FileManager.default.createSymbolicLink(
            atPath: link, withDestinationPath: unplugged)

        // Act
        try await runner.copyMixes(into: chosen).value

        // Assert
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: link) == unplugged)
        #expect(
            try Fixture.names(in: chosen.appending(path: "Night Drive")).count
                == Fixture.mixesEach)
    }
}

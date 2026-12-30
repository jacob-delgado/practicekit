import Foundation
import ImageIO
import Library
import Pipeline
import PracticeVocabulary
import Testing

/// Song › Choose Artwork…: a picture, or a song file's artwork, becomes
/// a library song's cover, and the cover it replaced comes back for Undo.
@MainActor
struct ChosenArtworkTests {
    @Test func aPicturesFileGivesThePicture() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let png = try CoverFixture.picture(as: .png)
        let file = workspace.url.appending(path: "Poster.png")
        try png.write(to: file)

        // Act
        let cover = try await ChosenArtwork.cover(from: file)

        // Assert
        #expect(try Self.size(of: cover) == CoverFixture.side)
    }

    @Test func aSongFilesArtworkIsTheCover() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let jpeg = try CoverFixture.picture(as: .jpeg)
        let file = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide", artwork: jpeg)

        // Act
        let cover = try await ChosenArtwork.cover(from: file)

        // Assert
        #expect(try Self.size(of: cover) == CoverFixture.side)
    }

    @Test func aPictureNamedAsNoKindOfFileIsReadAsOne() async throws {
        // Arrange: a PNG whose name says nothing of what it is
        let workspace = try Workspace()
        defer { workspace.remove() }
        let png = try CoverFixture.picture(as: .png)
        let file = workspace.url.appending(path: "Poster.data")
        try png.write(to: file)

        // Act
        let cover = try await ChosenArtwork.cover(from: file)

        // Assert: read as a picture, not looked in for a song's tags
        #expect(try Self.size(of: cover) == CoverFixture.side)
    }

    @Test func aSongFilesArtworkThatIsntAPictureIsSaidSo() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try await workspace.writeTaggedSong(
            named: "Harbor Road.m4a", title: "Harbor Road", artist: "The Tide",
            artwork: Data("not a picture".utf8))

        // Act & Assert: its artwork, not the file, isn't a picture
        await #expect(throws: ChosenArtwork.Unusable.artworkNotAPicture) {
            try await ChosenArtwork.cover(from: file)
        }
    }

    @Test func aSongFileWithoutArtworkGivesNone() async throws {
        // Arrange: a WAV, which carries no artwork
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = try workspace.writeSong(named: "Harbor Road.wav")

        // Act & Assert
        await #expect(throws: ChosenArtwork.Unusable.noArtwork) {
            try await ChosenArtwork.cover(from: file)
        }
    }

    @Test func aFileThatIsntAPictureIsRefused() async throws {
        // Arrange: named as a picture, holding none
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = workspace.url.appending(path: "Poster.png")
        try Data("not a picture".utf8).write(to: file)

        // Act & Assert
        await #expect(throws: ChosenArtwork.Unusable.notAPicture) {
            try await ChosenArtwork.cover(from: file)
        }
    }

    @Test func aFileNoLongerThereCantBeRead() async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let file = workspace.url.appending(path: "Poster.png")

        // Act & Assert
        await #expect(throws: ChosenArtwork.Unusable.unreadable) {
            try await ChosenArtwork.cover(from: file)
        }
    }

    @Test func aNewCoverReplacesTheOldWhichComesBack() async throws {
        // Arrange: Harbor Road with a PNG cover
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let png = try CoverFixture.picture(as: .png)
        try png.write(to: song.folder.appending(path: "cover.png"))
        let jpeg = try CoverFixture.picture(as: .jpeg)

        // Act
        let change = try await ChosenArtwork(library: workspace.library)
            .replaceCover(of: song.id, with: jpeg)

        // Assert: the JPEG its cover alone, as the library lists it, the
        // PNG handed back
        #expect(change.replaced == png)
        #expect(change.cover?.url.lastPathComponent == "cover.jpg")
        #expect(change.cover?.written != nil)
        #expect(try Self.covers(of: song) == ["cover.jpg"])
        #expect(try Data(contentsOf: song.folder.appending(path: "cover.jpg")) == jpeg)
    }

    @Test func coversAskedAtOnceAreWrittenInTheOrderAsked() async throws {
        // Arrange: Harbor Road with a PNG cover, as quick Undos and Redos
        // ask for covers one after another
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let png = try CoverFixture.picture(as: .png)
        try png.write(to: song.folder.appending(path: "cover.png"))
        let jpeg = try CoverFixture.picture(as: .jpeg)
        let writes = ChosenArtwork.Writes(ChosenArtwork(library: workspace.library))

        // Act: the JPEG, none, then the PNG again, asked before any is
        // written
        let asked = [
            writes.replaceCover(of: song.id, with: jpeg),
            writes.replaceCover(of: song.id, with: nil),
            writes.replaceCover(of: song.id, with: png),
        ]
        var replaced: [Data?] = []
        for write in asked { replaced.append(try await write.value.get().replaced) }

        // Assert: each replaced the one asked before it, the last kept
        #expect(replaced == [png, jpeg, nil])
        #expect(try Self.covers(of: song) == ["cover.png"])
    }

    @Test func aCoverAskedForWaitsForTheWriteAskedBeforeIt() async throws {
        // Arrange: Harbor Road, whose JPEG's write is held until let
        // through, each write saying it began
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let jpeg = try CoverFixture.picture(as: .jpeg)
        let artwork = ChosenArtwork(library: workspace.library)
        let held = HeldWrites()
        let writes = ChosenArtwork.Writes { song, cover in
            await held.begin(cover, holding: cover == jpeg)
            do throws(SongImporter.ArtworkFailure) {
                return .success(try await artwork.replaceCover(of: song, with: cover))
            } catch {
                return .failure(error)
            }
        }

        // Act: the JPEG asked for, then none, while the JPEG is held
        let first = writes.replaceCover(of: song.id, with: jpeg)
        let second = writes.replaceCover(of: song.id, with: nil)
        let secondBeganWhileHeld = await held.began(count: 2, within: .milliseconds(500))
        await held.letThrough()
        _ = await first.value
        _ = await second.value

        // Assert: none waited for the JPEG, and is the cover left
        #expect(!secondBeganWhileHeld)
        #expect(await held.began == [jpeg, nil])
        #expect(try Self.covers(of: song).isEmpty)
    }

    @Test func noCoverTakesTheCoverAway() async throws {
        // Arrange: what Undo puts back for a song that had no cover
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let jpeg = try CoverFixture.picture(as: .jpeg)
        try jpeg.write(to: song.folder.appending(path: "cover.jpg"))

        // Act
        let change = try await ChosenArtwork(library: workspace.library)
            .replaceCover(of: song.id, with: nil)

        // Assert
        #expect(change.replaced == jpeg)
        #expect(change.cover == nil)
        #expect(try Self.covers(of: song).isEmpty)
    }

    /// A cover found online is kept only for a song that has none by
    /// the time it arrives: one chosen meanwhile stays.
    @Test(arguments: [true, false])
    func aCoverFoundOnlineIsKeptOnlyWhereThereIsNone(hasOne: Bool) async throws {
        // Arrange
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        let chosen = try CoverFixture.picture(as: .png)
        if hasOne { try chosen.write(to: song.folder.appending(path: "cover.png")) }
        let found = try CoverFixture.picture(as: .jpeg)

        // Act
        let kept = try await ChosenArtwork(library: workspace.library)
            .keepFound(found, of: song.id)

        // Assert
        #expect(kept == !hasOne)
        #expect(try Self.covers(of: song) == [hasOne ? "cover.png" : "cover.jpg"])
    }

    @Test func aSongGoneIsSaidGoneAndNeverMadeAgain() async throws {
        // Arrange: the song's folder deleted as its cover was chosen
        let workspace = try Workspace()
        defer { workspace.remove() }
        let song = try CoverFixture.untracked("Harbor Road", in: workspace)
        try FileManager.default.removeItem(at: song.folder)
        let artwork = ChosenArtwork(library: workspace.library, trashFolder: { _ in nil })

        // Act & Assert
        await #expect(throws: SongImporter.ArtworkFailure.songGone) {
            try await artwork.replaceCover(of: song.id, with: CoverFixture.picture(as: .jpeg))
        }
        #expect(!FileManager.default.fileExists(atPath: song.folder.path(percentEncoded: false)))
    }

    @Test(arguments: [SongImporter.ArtworkFailure.libraryGone, .diskFull, .unwritable])
    func aSaveThatCanWorkAgainEndsInTryAgain(failure: SongImporter.ArtworkFailure) {
        // Act
        let sentence = ChosenArtwork.unsaved(failure, of: "Harbor Road")

        // Assert
        #expect(failure.canTryAgain)
        #expect(sentence.hasSuffix("choose Try Again."), "\(sentence)")
    }

    @Test func aSongInTheTrashIsPutBackFromTheSidebarsTrash() {
        // Act
        let sentence = ChosenArtwork.unsaved(.songInTheTrash, of: "Harbor Road")

        // Assert: the Trash a novice sees, not Finder's
        #expect(
            sentence
                == "“Harbor Road” is in the sidebar's Trash. Put Back takes it out and saves its "
                + "artwork.")
    }

    @Test func aSongGoneOffersNoTryAgain() {
        // Act
        let sentence = ChosenArtwork.unsaved(.songGone, of: "Harbor Road")

        // Assert
        #expect(!SongImporter.ArtworkFailure.songGone.canTryAgain)
        #expect(!sentence.contains("Try Again"))
    }

    /// The side of `cover`, a square picture, in pixels: made again from
    /// what was chosen, never its bytes, so read for what it shows.
    private static func size(of cover: Data) throws -> Int {
        let source = try #require(CGImageSourceCreateWithData(cover as CFData, nil))
        let properties = try #require(
            CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        try #require(properties[kCGImagePropertyPixelHeight] as? Int == width)
        return width
    }

    /// The covers in `song`'s folder, by name.
    private static func covers(of song: Song) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: song.folder.path(percentEncoded: false))
            .filter { CoverArt.names.contains($0) }.sorted()
    }
}

/// Cover writes that say they began, one held until let through.
private actor HeldWrites {
    /// The covers whose writes began, in the order they began.
    private(set) var began: [Data?] = []
    private var held: CheckedContinuation<Void, Never>?
    private var isLetThrough = false

    /// Says `cover`'s write began, and holds it while `holding`, until
    /// ``letThrough()``.
    func begin(_ cover: Data?, holding: Bool) async {
        began.append(cover)
        guard holding, !isLetThrough else { return }
        await withCheckedContinuation { held = $0 }
    }

    /// Lets the held write go on.
    func letThrough() {
        isLetThrough = true
        held?.resume()
        held = nil
    }

    /// Whether `count` writes began within `time`.
    func began(count: Int, within time: Duration) async -> Bool {
        let end = ContinuousClock.now + time
        while began.count < count, ContinuousClock.now < end {
            do {
                try await Task.sleep(for: .milliseconds(5))
            } catch {
                // Cancelled: say what began by now.
                break
            }
        }
        return began.count >= count
    }
}

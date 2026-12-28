import Audio
import Foundation
import Library
import PracticeVocabulary
import Testing

/// The notice of songs PracticeKit has no details for: what it says, and
/// Add Again's way through them.
struct SongsWithoutDetailsTests {
    /// `count` song folders found with no details.
    private static func folders(_ count: Int) -> [SongFolderFound] {
        (0..<count).map { _ in
            SongFolderFound(id: SongID(), folder: URL(filePath: "/Music/PracticeKit/Songs/x"))
        }
    }

    /// What the notice says of one song found without details.
    private static let oneFound: String =
        "A song in your library isn't listed: PracticeKit no longer has its details. Add "
        + "Again lists it with its tracks. Its name comes back only from a mix you "
        + "exported. Its sections, chords, lyrics, key, tempo, tuning and capo need setting "
        + "up again, and so does each person's setup: mix, speed, the Key you set, the click, "
        + "Match Your Tuner, chord shapes, rigs and tab part."

    /// What the notice says of three songs found without details.
    private static let threeFound: String =
        "Three songs in your library aren't listed: PracticeKit no longer has their details. "
        + "Add Again lists them with their tracks. Their names come back only from "
        + "mixes you exported. Their sections, chords, lyrics, key, tempo, tuning and capo "
        + "need setting up again, and so does each person's setup: mix, speed, the Key you set, "
        + "the click, Match Your Tuner, chord shapes, rigs and tab part."

    @Test(arguments: [(1, oneFound), (3, threeFound)])
    func songsFoundWithoutDetailsAreOfferedToAddAgain(count: Int, sentence: String) {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act
        notice.found(Self.folders(count))

        // Assert
        #expect(notice.isShown)
        #expect(notice.sentence == sentence)
        #expect(notice.canAddAgain)
        #expect(!notice.offersShowInFinder)
    }

    /// Song folders found with no details, each holding a whole set of
    /// tracks for each gain in its `sets`, nil for tracks written before
    /// PracticeKit kept their gain with them.
    private static func folders(holding sets: [[Decibels?]]) -> [SongFolderFound] {
        sets.map { gains in
            let folder = URL(filePath: "/Music/PracticeKit/Songs/x")
            return SongFolderFound(
                id: SongID(), folder: folder,
                completeStems: Dictionary(
                    uniqueKeysWithValues: gains.map { gain in
                        let stemsID = UUID()
                        let tracks = folder.appending(path: "stems-\(stemsID.uuidString)")
                        return (stemsID, StemFiles(in: tracks, storedGain: gain))
                    }))
        }
    }

    /// What the notice says of songs whose tracks keep no gain, after
    /// what it says of every song found: they may play quieter, as
    /// nothing else knows their gain, and tracks that needed no lowering
    /// lost nothing.
    @Test(
        arguments: [
            (
                [[nil]],
                oneFound + " It may play a little quieter, as an earlier PracticeKit made its "
                    + "tracks."
            ),
            (
                [[nil], [nil], [nil, nil]],
                threeFound + " They may play a little quieter, as an earlier PracticeKit made "
                    + "their tracks."
            ),
            (
                [[nil], [Decibels(-1)], []],
                threeFound + " One of them may play a little quieter, as an earlier "
                    + "PracticeKit made its tracks."
            ),
            (
                [[nil], [nil], [nil, Decibels(-1)]],
                threeFound + " Two of them may play a little quieter, as an earlier "
                    + "PracticeKit made their tracks."
            ),
        ] as [([[Decibels?]], String)])
    func songsWhoseTracksKeepNoGainAreSaidToPlayQuieter(sets: [[Decibels?]], sentence: String) {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act
        notice.found(Self.folders(holding: sets))

        // Assert
        #expect(notice.sentence == sentence)
    }

    /// How a song found keeps its tracks' gain.
    enum TracksGain: Sendable {
        /// In their tags.
        case kept
        /// Not at all, as an earlier PracticeKit made them.
        case notKept
        /// In tags that hold a gain that isn't one.
        case unreadable
    }

    /// A song folder found with no details, holding one whole set of
    /// tracks that keeps its gain as `gain` says.
    private static func folder(keeping gain: TracksGain) -> SongFolderFound {
        let folder = URL(filePath: "/Music/PracticeKit/Songs/x")
        let stemsID = UUID()
        let tracks = StemFiles(
            in: folder.appending(path: "stems-\(stemsID.uuidString)"),
            storedGain: gain == .kept ? Decibels(-1) : nil)
        return SongFolderFound(
            id: SongID(), folder: folder, completeStems: [stemsID: tracks],
            unreadableGains: gain == .unreadable ? [stemsID] : [])
    }

    /// A song whose tracks' gain tag isn't a gain may play quieter too,
    /// and the notice says why: not an earlier PracticeKit's tracks, but
    /// a gain it can't read. Each reason is said of its own songs.
    @Test(
        arguments: [
            (
                [.unreadable],
                oneFound + " It may play a little quieter, as PracticeKit can't read how much "
                    + "its tracks were turned down."
            ),
            (
                [.notKept, .unreadable, .kept],
                threeFound + " One of them may play a little quieter, as an earlier PracticeKit "
                    + "made its tracks. One of them may play a little quieter, as PracticeKit "
                    + "can't read how much its tracks were turned down."
            ),
        ] as [([TracksGain], String)])
    func songsWhoseGainCantBeReadAreSaidSo(gains: [TracksGain], sentence: String) {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act
        notice.found(gains.map(Self.folder(keeping:)))

        // Assert
        #expect(notice.sentence == sentence)
    }

    /// A folder whose tracks keep their gain plays as before, said
    /// nothing of, though older tracks beside them keep none: the newest,
    /// which Add Again lists it with, were made since tagging began.
    @Test(arguments: [[Decibels(-1.5)], [nil, Decibels(-1.5)]] as [[Decibels?]])
    func songsWhoseTracksKeepTheirGainAreNotSaidToPlayQuieter(sets: [Decibels?]) {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act
        notice.found(Self.folders(holding: [sets]))

        // Assert
        #expect(notice.sentence == Self.oneFound)
    }

    @Test func noSongsFoundWithoutDetailsShowNothing() {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act
        notice.found([])

        // Assert
        #expect(!notice.isShown)
    }

    /// Add Again counts the songs as it adds each, and goes once each is.
    @Test func addingAgainSaysHowFarItGot() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let found = Self.folders(3)
        notice.found(found)

        // Act: begun
        try notice.beginAdding()

        // Assert
        #expect(notice.sentence == "Adding 1 of 3 songs again…")
        #expect(notice.progress == 0)
        #expect(!notice.canAddAgain)

        // Act: two added
        try notice.added(found[0].id)
        try notice.added(found[1].id)

        // Assert
        #expect(notice.sentence == "Adding 3 of 3 songs again…")
        #expect(notice.progress == 2.0 / 3)

        // Act: done
        try notice.added(found[2].id)
        try notice.finished()

        // Assert
        #expect(!notice.isShown)
    }

    /// Songs whose tracks couldn't be read stay, said so, to add again.
    @Test func songsNotAddedAreSaidWithWhatToDo() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let found = Self.folders(2)
        notice.found(found)
        try notice.beginAdding()
        try notice.added(found[0].id)

        // Act
        try notice.couldNotAdd()
        try notice.finished()

        // Assert
        #expect(
            notice.sentence
                == "Couldn't add a song again, as its separated tracks couldn't be read. Check "
                + "that you can open its folder in Finder, then click Add Again.")
        #expect(notice.canAddAgain)
        #expect(notice.offersShowInFinder)
        #expect(notice.toShowInFinder == found.suffix(1).map(\.folder))
    }

    /// Stopped, Add Again offers the songs it didn't get to again, the
    /// one it couldn't add with them, as Add Again tries each again.
    @Test func stoppedItOffersTheSongsLeftAgain() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let found = Self.folders(4)
        notice.found(found)
        try notice.beginAdding()
        try notice.added(found[0].id)
        try notice.couldNotAdd()

        // Act
        try notice.stopped()

        // Assert
        #expect(notice.isShown)
        #expect(notice.progress == nil)
        #expect(notice.canAddAgain)
        #expect(notice.sentence.contains("Three songs"))
    }

    /// Put away, the notice stays away while the same songs are found,
    /// and comes back with another.
    @Test func putAwayItStaysAwayUntilAnotherSongIsFound() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let found = Self.folders(2)
        notice.found(found)

        // Act: put away, then the same found again
        try notice.putAway()
        notice.found(found)

        // Assert
        #expect(!notice.isShown)

        // Act: another found
        notice.found(found + Self.folders(1))

        // Assert
        #expect(notice.isShown)
        #expect(notice.sentence.contains("Three songs"))
    }

    @Test func addAgainIsRefusedWithNoneFound() {
        // Arrange
        var notice = SongsWithoutDetails()

        // Act & Assert
        #expect(throws: SongsWithoutDetails.Refusal.noneToAdd) { try notice.beginAdding() }
        #expect(throws: SongsWithoutDetails.Refusal.notAdding) { try notice.added(SongID()) }
        #expect(throws: SongsWithoutDetails.Refusal.notAdding) { try notice.nextToAdd() }
        #expect(throws: SongsWithoutDetails.Refusal.notAdding) { try notice.finished() }
        #expect(throws: SongsWithoutDetails.Refusal.notAdding) { try notice.stopped() }
    }

    @Test func addAgainAndDismissAreRefusedWhileItAdds() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        notice.found(Self.folders(1))
        try notice.beginAdding()

        // Act & Assert
        #expect(throws: SongsWithoutDetails.Refusal.adding) { try notice.beginAdding() }
        #expect(throws: SongsWithoutDetails.Refusal.adding) { try notice.putAway() }
    }

    /// A song another window's Add Again listed meanwhile is no longer
    /// named, as the read that lists it finds it, so this one's Add Again
    /// leaves its tracks unread; one still without details stays named.
    @Test func aSongListedMeanwhileIsNoLongerNamed() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let folders = Self.folders(2)
        notice.found(folders)
        try notice.beginAdding()

        // Act
        notice.found([folders[1]])

        // Assert
        #expect(!notice.names(folders[0].id))
        #expect(notice.names(folders[1].id))
    }

    /// Add Again hands out the songs one at a time, passing over one
    /// another window's Add Again listed meanwhile, counted as added, so
    /// its tracks aren't read again; then none.
    @Test func addAgainPassesOverASongListedMeanwhile() throws {
        // Arrange
        var notice = SongsWithoutDetails()
        let folders = Self.folders(3)
        notice.found(folders)
        try notice.beginAdding()
        let first = try notice.nextToAdd()
        try notice.added(folders[0].id)

        // Act: the second listed by another window, as the read after
        // its Add Again finds
        notice.found([folders[2]])
        let next = try notice.nextToAdd()

        // Assert
        #expect(first == folders[0])
        #expect(next == folders[2])
        #expect(notice.sentence == "Adding 3 of 3 songs again…")

        // Act: the last added
        try notice.added(folders[2].id)

        // Assert: none left
        #expect(try notice.nextToAdd() == nil)
    }
}

import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// Serialized: the saves Quit waits for are the app's, one count for all.
@MainActor
@Suite(.serialized)
struct TakeSavesTests {
    /// A second of a take recorded offline, a second into a silent song.
    private static func recording() throws -> Recording {
        let rate = 44_100.0
        let silence = [Float](repeating: 0, count: Int(rate * 4))
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [silence, silence], sampleRate: rate)
        }
        let player = try PracticePlayer(stems: stems, output: .offline)
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        try player.startRecording(channel: .first)
        _ = try player.renderOffline(frames: 44_100)
        return try #require(player.stopRecording())
    }

    /// A take being saved is waited for, as Quit waits: once every take
    /// is saved, its sound is beside the song, and its row given.
    @Test func aTakeBeingSavedIsWaitedForUntilItIsWritten() async throws {
        // Arrange
        let song = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }
        let recording = try Self.recording()
        let (sam, take) = (UUID(), UUID())

        // Act
        let saving = TakeSaves.save(
            recording, as: take, recordedBy: sam, in: song, sampleRate: 44_100)
        let stillSaving = await TakeSaves.stillSaving()
        let soundOnceSaved = FileManager.default.fileExists(
            atPath: TakeFiles.sound(of: take, recordedBy: sam, in: song).path(percentEncoded: false)
        )

        // Assert: written by the time the wait ends, not only by the task's
        #expect(stillSaving.isEmpty)
        #expect(soundOnceSaved)
        #expect(try await saving.value.id == take)
    }

    /// A take's save is known by the take's ID, the one Quit and leaving
    /// ask about while it saves, and Try Again writes the same take under
    /// it: were they two, a take accepted lost while it saved would be
    /// asked about again as it failed.
    @Test func aTakesSaveAndItsTryAgainAreTheTakesOwn() async throws {
        // Arrange: the take saved, then its sound gone, as a save that
        // failed leaves none
        let song = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }
        let sam = UUID()
        let save = TakeSave(
            try Self.recording(), recordedBy: sam, at: .now, in: song, sampleRate: 44_100)
        let saved = try await save.start().value
        let sound = TakeFiles.sound(of: save.id, recordedBy: sam, in: song)
        try FileManager.default.removeItem(at: sound)

        // Act
        let savedAgain = try save.again()

        // Assert: one take, its sound written again under its ID, alone
        #expect(saved.id == save.id)
        #expect(savedAgain.id == save.id)
        let theirs = try FileManager.default.contentsOfDirectory(
            atPath: TakeFiles.folder(recordedBy: sam, in: song).path(percentEncoded: false))
        #expect(theirs == [sound.lastPathComponent])
    }

    /// A save that hangs, as on a drive that stopped answering, holds
    /// Quit up only until the limit, then is said as not saved.
    @Test func aSaveHeldPastTheLimitIsNotWaitedForBeyondIt() async throws {
        // Arrange: a save that ends only once let go
        let (goAhead, letGo) = AsyncStream<Void>.makeStream()
        defer { letGo.finish() }
        let saving = TakeSaves.save(recordedBy: UUID()) { () async -> String? in
            for await _ in goAhead { break }
            return nil
        }

        // Act
        let inTime = await TakeSaves.stillSaving(after: .milliseconds(100))
        letGo.yield()
        let onceLetGo = await TakeSaves.stillSaving(after: .seconds(10))

        // Assert
        #expect(!inTime.isEmpty)
        #expect(onceLetGo.isEmpty)
        #expect(try await saving.value == nil)
    }

    /// Each take still being saved past the limit is known apart, by the
    /// ID its save was given, so leaving asks about one it hasn't yet
    /// (``LeavingQuestion/takesSaving``); one saved meanwhile isn't among
    /// them.
    @Test func eachTakeStillBeingSavedIsKnownByItsSave() async throws {
        // Arrange: one save held until let go, another done
        let (held, done) = (UUID(), UUID())
        let (goAhead, letGo) = AsyncStream<Void>.makeStream()
        defer { letGo.finish() }
        let holding = TakeSaves.save(as: held, recordedBy: UUID()) { () async -> String? in
            for await _ in goAhead { break }
            return nil
        }
        _ = try await TakeSaves.save(as: done, recordedBy: UUID()) { () -> String? in nil }.value

        // Act
        let stillSaving = await TakeSaves.stillSaving(after: .milliseconds(100))
        letGo.yield()
        _ = try await holding.value

        // Assert
        #expect(stillSaving == [held])
    }

    /// Someone's takes still being saved are waited for, and only theirs:
    /// another person's save, held up, holds up no wait for theirs.
    @Test func onlyAPersonsOwnSavesAreWaitedForThem() async throws {
        // Arrange: Alex's save and one of Sam's, each held until let go
        let (alex, sam) = (UUID(), UUID())
        let (alexsSave, samsSave) = (UUID(), UUID())
        let (alexGoesAhead, letAlexGo) = AsyncStream<Void>.makeStream()
        let (samGoesAhead, letSamGo) = AsyncStream<Void>.makeStream()
        let alexs = TakeSaves.save(as: alexsSave, recordedBy: alex) { () async -> String? in
            for await _ in alexGoesAhead { break }
            return nil
        }
        let sams = TakeSaves.save(as: samsSave, recordedBy: sam) { () async -> String? in
            for await _ in samGoesAhead { break }
            return nil
        }

        // Act
        let samsInTime = await TakeSaves.stillSaving(recordedBy: sam, after: .milliseconds(100))
        letSamGo.yield()
        _ = try await sams.value
        var waited = Set<UUID>()
        let wait = await ContinuousClock().measure {
            waited = await TakeSaves.stillSaving(recordedBy: sam, after: .seconds(30))
        }
        letAlexGo.yield()
        _ = try await alexs.value

        // Assert
        #expect(samsInTime == [samsSave])
        #expect(waited.isEmpty)
        #expect(wait < .seconds(10))
    }

    /// A removed person's takes are deleted once theirs being saved are:
    /// one recorded before they went but still being saved past the wait,
    /// landing after, is deleted as the library next opens. Here, as each
    /// person's saves are counted in one count for the app.
    @Test func aTakeOfTheirsSavedAfterTheWaitGoesTheNextTime() async throws {
        // Arrange: Sam on record as removed, and a take of Sam's whose save
        // is held until let go
        let library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)", directoryHint: .isDirectory)
        let song = SongFolder.folder(of: SongID(), in: LibraryLocation(folder: library))
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        let take = Take(samples: [Float](repeating: 0.1, count: 4_410), sourceStart: 0, speed: 1)
        let stopped = Date.now
        let removed = RemovedPeoplesTakes(in: LibraryLocation(folder: library))
        let sam = RemovedPersonFacts(id: UUID(), name: "Sam", removedAt: .now)
        let (goAhead, letGo) = AsyncStream<Void>.makeStream()
        defer { letGo.finish() }
        let holding = TakeSaves.save(recordedBy: sam.id) {
            for await _ in goAhead { break }
            return try TakeFiles.save(
                take, recordedBy: sam.id, at: stopped, in: song, sampleRate: 44_100)
        }

        // Act: deleted past the wait, the take saved, the library opened again
        try await removed.delete(sam, titles: [:], waitingAtMost: .milliseconds(100))
        letGo.yield()
        _ = try await holding.value
        let landedAfter = TakeFiles.count(in: song, practicing: sam.id, among: [sam.id]).yours
        try await removed.delete(sam, titles: [:])

        // Assert
        #expect(landedAfter == 1)
        #expect(TakeFiles.count(in: song, practicing: sam.id, among: [sam.id]).all == 0)
    }

    /// Someone else's save, held up on a slow drive, neither holds up the
    /// deletion of a removed person's takes nor fails it.
    @Test func someoneElsesSaveHoldsUpNoDeletionOfARemovedPersonsTakes() async throws {
        // Arrange: Sam noted as removed, and Alex's save held until let go
        let library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        let removed = RemovedPeoplesTakes(in: LibraryLocation(folder: library))
        let sam = RemovedPersonFacts(id: UUID(), name: "Sam", removedAt: .now)
        let (goAhead, letGo) = AsyncStream<Void>.makeStream()
        defer { letGo.finish() }
        let alexs = TakeSaves.save(recordedBy: UUID()) { () async -> String? in
            for await _ in goAhead { break }
            return nil
        }

        // Act
        var deleted: Result<Void, any Error> = .success(())
        let wait = await ContinuousClock().measure {
            deleted = await Task {
                try await removed.delete(sam, titles: [:], waitingAtMost: .seconds(5))
            }
            .result
        }
        letGo.yield()
        _ = try await alexs.value

        // Assert
        #expect(throws: Never.self) { try deleted.get() }
        #expect(wait < .seconds(4))
    }
}

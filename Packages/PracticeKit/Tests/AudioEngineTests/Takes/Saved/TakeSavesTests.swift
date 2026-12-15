import Audio
import AudioEngine
import Foundation
import Library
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
        try player.startRecording(channel: 0)
        _ = try player.renderOffline(frames: 44_100)
        return try #require(player.stopRecording())
    }

    /// A take being saved is waited for, as Quit waits: once every take
    /// is saved, the song lists it.
    @Test func aTakeBeingSavedIsWaitedForUntilItIsWritten() async throws {
        // Arrange
        let song = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: song, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: song) }
        let recording = try Self.recording()
        let sam = UUID()

        // Act
        let saving = TakeSaves.save(recording, recordedBy: sam, in: song, sampleRate: 44_100)
        let stillSaving = await TakeSaves.stillSaving()
        let listedOnceSaved = TakeFiles.list(recordedBy: sam, in: song).count

        // Assert: written by the time the wait ends, not only by the task's
        #expect(stillSaving.isEmpty)
        #expect(listedOnceSaved == 1)
        #expect(try await saving.value == nil)
    }

    /// A save that hangs, as on a drive that stopped answering, holds
    /// Quit up only until the limit, then is said as not saved.
    @Test func aSaveHeldPastTheLimitIsNotWaitedForBeyondIt() async throws {
        // Arrange: a save that ends only once let go
        let letGo = DispatchSemaphore(value: 0)
        let saving = TakeSaves.save { () -> String? in
            letGo.wait()
            return nil
        }

        // Act
        let inTime = await TakeSaves.stillSaving(after: .milliseconds(100))
        letGo.signal()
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
        let letGo = DispatchSemaphore(value: 0)
        let holding = TakeSaves.save(as: held) { () -> String? in
            letGo.wait()
            return nil
        }
        _ = try await TakeSaves.save(as: done) { () -> String? in nil }.value

        // Act
        let stillSaving = await TakeSaves.stillSaving(after: .milliseconds(100))
        letGo.signal()
        _ = try await holding.value

        // Assert
        #expect(stillSaving == [held])
    }

    /// A removed person's takes are deleted once the takes being saved
    /// are: one still being saved past the wait could be theirs, landing
    /// after, so they stay listed, to delete again as the library next
    /// opens. Here, as the saves Quit waits for are one count for all.
    @Test func aTakeStillBeingSavedKeepsARemovedPersonListed() async throws {
        // Arrange: Sam noted as removed, and a save held until let go
        let library = FileManager.default.temporaryDirectory.appending(
            path: "TakeSaves-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: library) }
        let removed = RemovedPeoplesTakes(in: LibraryLocation(folder: library))
        let sam = RemovedPeoplesTakes.Removed(id: UUID(), name: "Sam")
        try removed.add(sam)
        let letGo = DispatchSemaphore(value: 0)
        let holding = TakeSaves.save { () -> String? in
            letGo.wait()
            return nil
        }

        // Act
        await #expect(throws: RemovedPeoplesTakes.DeleteFailure.stillSaving) {
            try await removed.delete(sam, waitingAtMost: .milliseconds(100))
        }
        letGo.signal()
        _ = try await holding.value

        // Assert
        #expect(try removed.waiting() == [sam])
    }
}

import Audio
import AudioEngine
import Foundation
import Library
import PracticeVocabulary
import Testing

/// The player stopping by itself, at the song's end or after the loop's
/// times, and what lets it play on: Play, a seek, a new loop or number of
/// times.
@MainActor
struct PracticePlayerHaltTests {
    private static let sampleRate = 44_100.0

    private func player() throws -> PracticePlayer {
        let frames = Int(2 * Self.sampleRate)
        let tone = (0..<frames).map {
            Float(0.5 * sin(2 * .pi * 440 * Double($0) / Self.sampleRate))
        }
        var stems: [Stem: AudioSamples] = [:]
        for stem in Stem.allCases {
            stems[stem] = AudioSamples(channels: [tone, tone], sampleRate: Self.sampleRate)
        }
        return try PracticePlayer(stems: stems, output: .offline)
    }

    @Test func playingToTheEndSaysSoUntilASeek() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)
        let ended = player.halt

        // Act: before the audio thread takes the seek up
        player.seek(toSeconds: 0)

        // Assert
        #expect(ended == .endOfSong)
        #expect(player.halt == nil)
    }

    @Test func stoppingAfterTheLoopsPassesSaysSoUntilASeek() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: before the audio thread takes the seek up
        player.seek(toSeconds: 0)

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func playingFromTheLoopsStartAfterItsPassesPlaysThemAgain() throws {
        // Arrange: a half-second loop played its one pass, then paused
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        player.pause()

        // Act: Play from the loop's start
        player.seek(toSeconds: 0)
        player.play()
        let rendered = try player.renderOffline(frames: 8_192)

        // Assert: it sounds and moves
        #expect((rendered.channels[0].map(abs).max() ?? 0) > 0.05)
        #expect(player.position > 0)
        #expect(player.halt == nil)

        // Act: on past the pass
        _ = try player.renderOffline(frames: 22_050)

        // Assert: it stops after the pass again
        #expect(player.halt == .passesDone)
    }

    @Test func playingSaysNoHalt() throws {
        // Arrange
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 2

        // Act: into the loop's second time
        player.play()
        _ = try player.renderOffline(frames: 30_000)

        // Assert
        #expect(player.halt == nil)
    }

    @Test func aHaltOutlastsAPause() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)

        // Act
        player.pause()
        _ = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(player.halt == .endOfSong)
    }

    @Test func moreTimesThanTheLoopPlayedLetItPlayOn() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: once the audio thread takes the new number up
        player.stopAfterPasses = 3
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func aNewLoopPlaysOnAfterTheOldOnesPasses() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: once the audio thread takes the new loop up, and a block on
        player.loop = 22_050..<44_100
        _ = try player.renderOffline(frames: 1_024)
        let takenUp = player.position
        _ = try player.renderOffline(frames: 1_024)

        // Assert: playing again, the playhead a block on
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
        #expect(player.position == takenUp + 1_024)
    }

    @Test func aNewLoopLeavesTheSongsEnd() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)

        // Act: once the audio thread takes the new loop up
        player.loop = 0..<22_050
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(player.halt == .endOfSong)
    }

    @Test func aChangedLoopPlaysOnBeforeTheAudioThreadTakesItUp() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: with no block rendered since
        player.loop = nil

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func moreTimesPlayOnBeforeTheAudioThreadTakesThemUp() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)
        let stopped = player.halt

        // Act: with no block rendered since
        player.stopAfterPasses = 3

        // Assert
        #expect(stopped == .passesDone)
        #expect(player.halt == nil)
    }

    @Test func theSameLoopSetAgainLeavesItsPassesDone() throws {
        // Arrange: a half-second loop played its one pass
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 1
        player.play()
        _ = try player.renderOffline(frames: 44_100)

        // Act: with no block rendered since
        player.loop = 0..<22_050

        // Assert
        #expect(player.halt == .passesDone)
    }

    @Test func aLoopNotTakenUpYetLeavesTheSongsEnd() throws {
        // Arrange: the two-second song, played past its end
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 2 * 44_100 + 4_096)

        // Act: with no block rendered since
        player.loop = 0..<22_050

        // Assert
        #expect(player.halt == .endOfSong)
    }

    /// A change of a loop that played its times, made while paused.
    enum LoopChange: String, CaseIterable, Sendable {
        case cleared, edgeNudged, newLoop, fewerTimes, moreTimes

        @MainActor func make(on player: PracticePlayer) {
            switch self {
            case .cleared: player.loop = nil
            case .edgeNudged: player.loop = 0..<20_000
            case .newLoop: player.loop = 22_050..<44_100
            case .fewerTimes: player.stopAfterPasses = 2
            case .moreTimes: player.stopAfterPasses = 5
            }
        }
    }

    @Test(arguments: LoopChange.allCases)
    func aTakeRecordedAfterChangingAFinishedLoopRecordsOn(_ change: LoopChange) throws {
        // Arrange: a half-second loop played its three times, paused as
        // the player's model pauses it, then changed, the change taken up
        // by a block while paused
        let player = try player()
        player.loop = 0..<22_050
        player.stopAfterPasses = 3
        player.play()
        _ = try player.renderOffline(frames: 80_000)
        try #require(player.halt == .passesDone)
        player.pause()
        _ = try player.renderOffline(frames: 1_024)
        change.make(on: player)
        _ = try player.renderOffline(frames: 1_024)

        // Act: Record, which plays the song on, followed as the model
        // follows a take
        var playback = SongPlayback.paused(.off)
        let pass = RecordingAlong.Pass(begunAfter: player.completedLoopPasses, halt: player.halt)
        let record = playback.record(answering: pass, after: player.halt)
        player.play()
        _ = try player.renderOffline(frames: 8_192)
        let ending = playback.loopPlayed(times: player.completedLoopPasses)

        // Assert: the take begun, and recording still
        #expect(record == .takeBegins(playingFrom: .whereItIs, replacing: .off))
        #expect(ending == nil)
        #expect(playback.isRecording)
    }
}

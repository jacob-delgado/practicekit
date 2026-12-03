import Audio
import AudioEngine
import Foundation
import Library
import Testing

@MainActor
struct PracticePlayerTests {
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

    @Test func playingThroughAVAudioEngineProducesSoundAndMovesThePosition() throws {
        // Arrange
        let player = try player()
        player.play()

        // Act
        let rendered = try player.renderOffline(frames: 8_192)

        // Assert
        #expect(rendered.channels.count == 2)
        #expect((rendered.channels[0].map(abs).max() ?? 0) > 0.05)
        #expect(player.position == 8_192)
    }

    @Test func pausingStopsTheSoundAndThePosition() throws {
        // Arrange
        let player = try player()
        player.play()
        _ = try player.renderOffline(frames: 4_096)
        player.pause()

        // Act
        let rendered = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(rendered.channels[0].allSatisfy { $0 == 0 })
        #expect(player.position == 4_096)
    }

    @Test func seekingMovesThePositionBeforeTheNextBlock() throws {
        // Arrange
        let player = try player()
        player.play()

        // Act
        player.seek(toSeconds: 1)
        _ = try player.renderOffline(frames: 1_024)

        // Assert
        #expect(player.position == 44_100 + 1_024)
    }

    @Test func theSpeedSetsHowFastTheSongAdvances() throws {
        // Arrange
        let player = try player()
        player.speed = 0.75
        player.play()

        // Act
        _ = try player.renderOffline(frames: 4_096)

        // Assert
        #expect(player.position == 3_072)
    }
}

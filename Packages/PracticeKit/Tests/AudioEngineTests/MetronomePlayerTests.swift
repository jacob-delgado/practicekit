import AudioEngine
import Metronome
import Testing

@MainActor
struct MetronomePlayerTests {
    private static func onsets(_ samples: [Float]) -> Int {
        var count = 0
        var index = 0
        while index < samples.count {
            if samples[index] != 0 {
                count += 1
                index += 2_000
            } else {
                index += 1
            }
        }
        return count
    }

    @Test func aStoppedMetronomeIsSilent() throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)

        // Act
        let samples = try metronome.renderOffline(frames: 48_000)

        // Assert
        #expect(samples.allSatisfy { $0 == 0 })
        #expect(metronome.beat == nil)
    }

    @Test func aStartedMetronomeClicksOnEveryBeat() throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        metronome.settings = settings

        // Act
        metronome.start()
        let samples = try metronome.renderOffline(frames: 48_000 * 2)

        // Assert: four beats in two seconds at 120 BPM
        #expect(Self.onsets(samples) == 4)
        #expect(metronome.beat == 3)
    }

    @Test func latencyIsOnlyReportedForADevice() throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)

        // Act
        let latency = metronome.outputLatency

        // Assert
        #expect(latency == nil)
    }
}

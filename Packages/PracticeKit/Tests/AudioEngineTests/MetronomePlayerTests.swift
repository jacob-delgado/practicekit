import AVFoundation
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

    @Test func itCountsInUntilTheFirstBeatAfterItsCountInBar() throws {
        // Arrange: a bar of four counted in at 120 BPM, two seconds, played
        // to a tenth of a second before the next bar's first beat
        let metronome = try MetronomePlayer(output: .offline)
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.countInBars = 1
        metronome.settings = settings
        metronome.start()
        _ = try metronome.renderOffline(frames: 48_000 * 2 - 4_800)
        let inTheCountIn = metronome.isCountingIn

        // Act: on past that beat
        _ = try metronome.renderOffline(frames: 9_600)

        // Assert
        #expect(inTheCountIn)
        #expect(!metronome.isCountingIn)
    }

    /// A change of sound device stops the engine, which renders no more:
    /// what it last published is no longer so.
    @Test func anEngineStoppedInTheCountInCountsNothingInAndLightsNoBeat() throws {
        // Arrange: a bar counted in at 120 BPM, its first half second played
        let engine = AVAudioEngine()
        let metronome = try MetronomePlayer(engine: engine)
        var settings = MetronomeSettings()
        settings.tempoBPM = 120
        settings.countInBars = 1
        metronome.settings = settings
        metronome.start()
        _ = try metronome.renderOffline(frames: 24_000)

        // Act: the engine stops itself, as a change of sound device stops it
        engine.stop()

        // Assert
        #expect(metronome.isRunning)
        #expect(!metronome.isCountingIn)
        #expect(metronome.beat == nil)
    }

    @Test func latencyIsOnlyReportedForADevice() throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)

        // Act
        let latency = metronome.outputLatency

        // Assert
        #expect(latency == nil)
    }

    @Test func aTempoChangeWhileRunningTakesEffectWithoutRestarting() throws {
        // Arrange: 60 BPM, one beat in the first second
        let metronome = try MetronomePlayer(output: .offline)
        var settings = MetronomeSettings()
        settings.tempoBPM = 60
        metronome.settings = settings
        metronome.start()
        let first = try metronome.renderOffline(frames: 48_000)

        // Act: twice as fast for the next two seconds
        settings.tempoBPM = 120
        metronome.settings = settings
        let next = try metronome.renderOffline(frames: 96_000)

        // Assert
        #expect(Self.onsets(first) == 1)
        #expect(Self.onsets(next) == 4)
    }

    @Test func stoppingFallsSilent() throws {
        // Arrange
        let metronome = try MetronomePlayer(output: .offline)
        metronome.start()
        _ = try metronome.renderOffline(frames: 4_800)

        // Act
        metronome.stop()
        let after = try metronome.renderOffline(frames: 48_000)

        // Assert
        #expect(after.allSatisfy { $0 == 0 })
        #expect(!metronome.isRunning && metronome.beat == nil)
    }
}

import AVFAudio
import AudioEngine
import Testing

/// The rig on an engine in manual rendering mode, as the package's tests
/// open no sound device: it connects, starts and stops as it would on the
/// Mac's devices.
@MainActor
struct RigPlayerTests {
    private static let rate = 48_000.0

    /// A count of what the rig told, kept on the main actor.
    private final class Told {
        var times = 0
    }

    /// An engine rendering offline, its input fed nothing.
    private static func engineWithNoDevice() throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        let fed = engine.inputNode.setManualRenderingInputPCMFormat(format) { _ in nil }
        try #require(fed)
        return engine
    }

    @Test func aLoopersLatencyIsMeasuredAgainAtEachStart() throws {
        // Arrange: a looper in a rig that played and stopped, its latency
        // left from other devices, as when only the output changed
        let engine = try Self.engineWithNoDevice()
        let rig = RigPlayer(engine: engine)
        let looper = RigLooper(sampleRate: Self.rate)
        try rig.start()
        try rig.attach(looper, wet: true)
        rig.stop()
        looper.latencyFrames = 4_800

        // Act
        try rig.start()

        // Assert: measured on the devices there are now, none offline
        #expect(looper.latencyFrames == 0)
    }

    @Test func aDeviceChangeStopsTheRigAndSaysSo() async throws {
        // Arrange: playing
        let engine = try Self.engineWithNoDevice()
        let rig = RigPlayer(engine: engine)
        let told = Told()
        rig.stoppedByDeviceChange = { told.times += 1 }
        try rig.start()

        // Act: the engine's change, posted from its own queue
        await Task.detached {
            NotificationCenter.default.post(
                name: .AVAudioEngineConfigurationChange, object: engine)
        }.value
        for _ in 0..<100 where told.times == 0 { await Task.yield() }

        // Assert: stopped, and said through its own callback, which the
        // app tells apart from a rewired engine that couldn't start
        #expect(told.times == 1)
        #expect(!rig.isRunning)
    }
}

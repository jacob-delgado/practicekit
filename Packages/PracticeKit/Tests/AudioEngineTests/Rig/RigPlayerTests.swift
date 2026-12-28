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

    @Test(arguments: [0, 1])
    func theMeterHearsTheInputSettingsChose(guitarIn: Int) async throws {
        // Arrange: a two-input interface, the guitar in one input, Settings
        // choosing it
        let interface = try TwoInputInterface(guitarIn: guitarIn)
        let rig = RigPlayer(engine: interface.engine)
        rig.inputChannel = InputChannel(index: guitarIn)
        try rig.start()

        // Act: played, then a minute at most for the meter's tap, which
        // its own thread is handed: counted from here, as the test may
        // start long after the target's run did
        try interface.play()
        let limit = ContinuousClock.now + .seconds(60)
        while rig.inputLevel == 0, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }

        // Assert: the guitar's level, not the silent input's
        #expect(rig.inputLevel > 0.4)
        rig.stop()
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

/// What the engine refuses as the rig is wired: said, never a crash.
@MainActor
struct RigPlayerRefusalTests {
    private static let rate = 48_000.0

    private static func engineWithNoDevice() throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 512)
        let fed = engine.inputNode.setManualRenderingInputPCMFormat(format) { _ in nil }
        try #require(fed)
        return engine
    }

    @Test func aLooperTheEngineWontTapStopsTheRigUntilItStartsAgain() throws {
        // Arrange: playing, the rig's last unit, the room, tapped already,
        // so the looper's tap after the rig is refused
        let engine = try Self.engineWithNoDevice()
        let rig = RigPlayer(engine: engine)
        try rig.start()
        let room = try #require(engine.attachedNodes.first { $0 is AVAudioUnitReverb })
        try room.installAudioTap(onBus: 0, bufferSize: 4_800, format: nil) { _, _ in }
        let looper = RigLooper(sampleRate: Self.rate)

        // Act & Assert: the looper put in, recording through the rig, refused
        #expect(throws: RigPlayer.Failure.noInput) { try rig.attach(looper, wet: true) }

        // Assert: stopped, never playing while the looper isn't heard
        #expect(!rig.isRunning)

        // Act: the tap in the way gone, the rig turned on again
        room.removeTap(onBus: 0)
        try rig.start()

        // Assert: wired anew, the looper tapping the rig again, so the
        // room takes no second tap
        #expect(rig.isRunning)
        #expect(throws: (any Error).self) {
            try room.installAudioTap(onBus: 0, bufferSize: 4_800, format: nil) { _, _ in }
        }
    }

    @Test func aLooperSwitchedAsTheEngineRefusesRecordsAsLastChosenOnceStarted() throws {
        // Arrange: stopped, the looper recording the guitar as it comes in,
        // and the rig's first unit, the gate, out of the engine, so the
        // guitar can't go back to it alone
        let engine = try Self.engineWithNoDevice()
        let rig = RigPlayer(engine: engine)
        try rig.start()
        let looper = RigLooper(sampleRate: Self.rate)
        try rig.attach(looper, wet: false)
        rig.stop()
        let gate = try #require(
            engine.attachedNodes.first { type(of: $0) == AVAudioUnitEffect.self })
        engine.detach(gate)

        // Act & Assert: switched to record through the rig, refused
        #expect(throws: RigPlayer.Failure.noInput) { try rig.captureLooper(wet: true) }

        // Act: turned on again
        try rig.start()

        // Assert: recording through the rig, as last chosen, its tap on the
        // room, which takes no second
        let room = try #require(engine.attachedNodes.first { $0 is AVAudioUnitReverb })
        #expect(throws: (any Error).self) {
            try room.installAudioTap(onBus: 0, bufferSize: 4_800, format: nil) { _, _ in }
        }
    }
}

@preconcurrency import AVFoundation
import Accelerate
import AudioEngine
import Foundation
import PracticeVocabulary
import Testing

@MainActor
struct RigChainTests {
    private static let rate = 48_000.0

    /// Renders half a second of a 220 Hz tone `amplitude` high, then
    /// `tail` seconds of silence, through `rig`.
    private static func render(
        _ rig: Rig, amplitude: Double = 0.3, tail: Double = 0.5
    ) throws -> [Float] {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let chain = RigChain()
        try chain.connect(
            from: player, playing: .alone(0), to: engine.mainMixerNode, in: engine, format: format)
        chain.apply(rig)
        let tone = try #require(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate / 2)))
        tone.frameLength = tone.frameCapacity
        for channel in 0..<2 {
            for frame in 0..<Int(tone.frameLength) {
                tone.floatChannelData?[channel][frame] = Float(
                    amplitude * sin(2 * .pi * 220 * Double(frame) / rate))
            }
        }
        try engine.start()
        player.scheduleBuffer(tone)
        try player.playAudio()
        let total = Int(rate * (0.5 + tail))
        let block = try #require(
            AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096))
        var output: [Float] = []
        while output.count < total {
            _ = try engine.renderOffline(4_096, to: block)
            output += UnsafeBufferPointer(
                start: block.floatChannelData?[0], count: Int(block.frameLength))
        }
        engine.stop()
        return Array(output.prefix(total))
    }

    /// Everything off: no pedals, no amp gain, no cabinet.
    private static var bypassed: Rig {
        var rig = Rig(name: "Off")
        rig.room.isOn = false
        rig.amp.gain = 0
        rig.cabinet = .direct
        return rig
    }

    private static func energy(_ samples: ArraySlice<Float>) -> Float {
        vDSP.sumOfSquares(Array(samples)) / Float(max(samples.count, 1))
    }

    /// The share of energy above about 1 kHz: a crude measure of harmonics.
    private static func brightness(_ samples: [Float]) -> Float {
        let steady = Array(samples[4_800..<21_200])
        let differences = zip(steady.dropFirst(), steady).map { $0 - $1 }
        return energy(differences[...]) / max(energy(steady[...]), 1e-9)
    }

    /// How the rig plays the input chosen among those the device has: a
    /// Stereo Pedal chosen on a device with one input, its second side
    /// gone, plays that input alone, as one would, passed through or not.
    @Test(arguments: [
        (InputChannel.stereoPair, 1, true, RigChain.Route.alone(0)),
        (.stereoPair, 1, false, .alone(0)),
        (.stereoPair, 2, true, .stereo),
        (.stereoPair, 2, false, .folded),
        (.single(1), 2, false, .alone(1)),
        (.single(1), 1, true, .alone(0)),
        (.single(1), 1, false, .alone(0)),
    ])
    func theRouteFollowsTheInputsThereAre(
        channel: InputChannel, inputs: Int, passingThrough: Bool, route: RigChain.Route
    ) {
        // Act
        let played = RigChain.Route(channel, among: inputs, passingThrough: passingThrough)

        // Assert
        #expect(played == route)
    }

    @Test func aRigWithEverythingOffLetsTheGuitarThrough() throws {
        // Act
        let output = try Self.render(Self.bypassed)

        // Assert: the tone's level comes through, and nothing after it
        let level = Self.energy(output[4_800..<21_200])
        #expect(abs(level - 0.045) < 0.01, "a 0.3 sine has energy 0.045; got \(level)")
        #expect(Self.energy(output[26_400..<48_000]) < 1e-6)
    }

    @Test func driveAddsHarmonics() throws {
        // Arrange
        var driven = Self.bypassed
        driven.drive.isOn = true
        driven.drive.drive = 9

        // Act
        let clean = Self.brightness(try Self.render(Self.bypassed))
        let dirty = Self.brightness(try Self.render(driven))

        // Assert
        #expect(dirty > clean * 2, "clean \(clean), driven \(dirty)")
    }

    @Test func echoKeepsSoundingAfterTheNote() throws {
        // Arrange
        var echoed = Self.bypassed
        echoed.echo.isOn = true
        echoed.echo.time = 2
        echoed.echo.mix = 6

        // Act
        let tail = Self.energy(try Self.render(echoed)[26_400..<48_000])

        // Assert
        #expect(tail > 1e-4, "tail energy \(tail)")
    }

    @Test func theGateShutsOffPlayingQuieterThanItsThreshold() throws {
        // Arrange: a tone at -40 dB, over the gate's lowest threshold
        // (-80 dB) and under its highest (-30 dB)
        var open = Self.bypassed
        open.gate.isOn = true
        open.gate.threshold = 0
        var shut = open
        shut.gate.threshold = 10

        // Act
        let heard = Self.energy(try Self.render(open, amplitude: 0.01)[12_000..<24_000])
        let gated = Self.energy(try Self.render(shut, amplitude: 0.01)[12_000..<24_000])

        // Assert
        #expect(gated < heard / 100, "open \(heard), shut \(gated)")
    }

    @Test func aSourceOutsideTheEngineIsAnErrorNotACrash() throws {
        // Arrange
        let engine = AVAudioEngine()
        let format = try #require(
            AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let outside = AVAudioPlayerNode()

        // Act & Assert
        #expect(throws: (any Error).self) {
            try RigChain().connect(
                from: outside, playing: .alone(0), to: engine.mainMixerNode, in: engine,
                format: format)
        }
    }

    @Test func theStarterRigsAreSavedAndReadBack() throws {
        // Act
        let starters = Rig.starters
        let read = try JSONDecoder().decode([Rig].self, from: JSONEncoder().encode(starters))

        // Assert
        #expect(read == starters)
        #expect(starters.map(\.name) == ["Clean", "Crunch", "Lead", "Ambient"])
    }
}

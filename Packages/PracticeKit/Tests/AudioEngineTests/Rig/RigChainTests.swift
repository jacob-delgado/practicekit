@preconcurrency import AVFoundation
import Accelerate
import AudioEngine
import Foundation
import Testing

@MainActor
struct RigChainTests {
    private static let rate = 48_000.0

    /// Renders half a second of a 220 Hz tone, then `tail` seconds of
    /// silence, through `rig`.
    private static func render(_ rig: Rig, tail: Double = 0.5) throws -> [Float] {
        let engine = AVAudioEngine()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2))
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let chain = RigChain()
        chain.connect(from: player, to: engine.mainMixerNode, in: engine, format: format)
        chain.apply(rig)
        let tone = try #require(
            AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate / 2)))
        tone.frameLength = tone.frameCapacity
        for channel in 0..<2 {
            for frame in 0..<Int(tone.frameLength) {
                tone.floatChannelData?[channel][frame] = Float(
                    0.3 * sin(2 * .pi * 220 * Double(frame) / rate))
            }
        }
        try engine.start()
        player.scheduleBuffer(tone)
        player.play()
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

    @Test func theStarterRigsAreSavedAndReadBack() throws {
        // Act
        let starters = Rig.starters
        let read = try JSONDecoder().decode([Rig].self, from: JSONEncoder().encode(starters))

        // Assert
        #expect(read == starters)
        #expect(starters.map(\.name) == ["Clean", "Crunch", "Lead", "Ambient"])
    }
}

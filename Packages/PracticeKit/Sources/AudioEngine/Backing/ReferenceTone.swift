@preconcurrency import AVFoundation
import Tuner

/// Plays plucked notes and chords: the tuner's reference string, Learn's
/// and the Quiz's notes and chords, the chord step's, and a scale or
/// chords over a drone, rendered whole (``play(_:)``). Each is a string
/// made with the Karplus-Strong method (`PluckedString`), so no recorded
/// audio is needed, and each plays in place of the one before.
@MainActor
public final class ReferenceTone {
    private let engine: AVAudioEngine
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat?
    private let isSilent: Bool
    /// Until when the latest sound plays, if it does, out of the device
    /// too: its output's latency counts, which over AirPlay can be seconds.
    /// Nil once it was stopped, or with none heard, the tone silent or the
    /// engine refusing it.
    public private(set) var soundsUntil: ContinuousClock.Instant?

    /// A tone player; `silent` renders nothing audible, for tests.
    /// Nothing is connected until the first sound.
    public convenience init(silent: Bool = false) {
        self.init(engine: AVAudioEngine(), silent: silent)
    }

    /// A tone player on `engine`: for tests, one in manual rendering mode,
    /// which plays with no sound device.
    package init(engine: AVAudioEngine, silent: Bool = false) {
        self.engine = engine
        isSilent = silent
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        engine.attach(player)
    }

    /// Plucks a string sounding `note` (MIDI, A4 is 69) with A4 at
    /// `pitchOfA`, the person's, ringing four seconds: long enough to
    /// hear the tuner's reference beside the string tuned to it.
    public func pluck(_ note: Int, at pitchOfA: PitchOfA) {
        let hertz = pitchOfA.hertz(ofMIDI: note)
        guard !isSilent, let format, let buffer = Self.pluck(hertz: hertz, format: format) else {
            return
        }
        sound(buffer, format: format)
    }

    /// Strums strings sounding `notes` (MIDI), lowest first, a little
    /// apart, as a chord, with A4 at `pitchOfA`: for hearing a chord shape
    /// or a change.
    public func strum(_ notes: [Int], at pitchOfA: PitchOfA) {
        guard !notes.isEmpty else { return }
        play(Self.strum(notes, at: pitchOfA, sampleRate: rate))
    }

    /// The rate ``play(_:)`` expects its samples at.
    public var rate: Double { format?.sampleRate ?? 48_000 }

    /// Plays `samples`, rendered at ``rate``, once, in place of whatever
    /// was playing: a scale over a drone, say.
    public func play(_ samples: [Float]) {
        guard !isSilent, let format, let buffer = Self.buffer(samples, format: format) else {
            return
        }
        sound(buffer, format: format)
    }

    /// Stops whatever is playing: a pluck, a strum, or samples such as a
    /// scale over a drone.
    public func stop() {
        player.stop()
        soundsUntil = nil
    }

    /// Plays `buffer` in place of whatever was playing.
    private func sound(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) {
        do {
            try startPlaying(buffer, format: format)
            let length = Double(buffer.frameLength) / format.sampleRate
            soundsUntil = .now + .seconds(length + engine.outputNode.presentationLatency)
        } catch {
            // Carrying on unheard: the engine refuses the player, or can't
            // start or play, only with no sound device, or with the device
            // gone between the start and the play. No state depends on the
            // tone, but the tuner's reference, a lesson's note, a Quiz ear
            // question or the chord step goes silent, and nothing says so
            // yet (#580); the next sound starts the engine again.
            stop()
        }
    }

    /// Starts the engine if it isn't running, connecting the player to it
    /// the first time, and plays `buffer` in place of whatever was playing.
    private func startPlaying(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) throws {
        if !engine.isRunning {
            try engine.connectToMainMixerIfUnconnected(player, format: format)
            try engine.start()
        }
        player.stop()
        player.scheduleBuffer(buffer)
        try player.playAudio()
    }

    /// The samples of a strum of `notes` (MIDI) with A4 at `pitchOfA`:
    /// each string plucked `spread` seconds after the one before, mixed and
    /// kept within -1 to 1.
    public nonisolated static func strum(
        _ notes: [Int], at pitchOfA: PitchOfA, sampleRate: Double, spread: Double = 0.025,
        seconds: Double = 2
    ) -> [Float] {
        let offset = Int(sampleRate * spread)
        var mix = [Float](repeating: 0, count: Int(sampleRate * seconds) + offset * notes.count)
        for (index, note) in notes.enumerated() {
            let pitch = pitchOfA.hertz(ofMIDI: note)
            for (frame, sample) in pluck(hertz: pitch, sampleRate: sampleRate, seconds: seconds)
                .enumerated()
            {
                mix[index * offset + frame] += sample
            }
        }
        let peak = mix.map(abs).max() ?? 0
        return peak > 0.9 ? mix.map { $0 * 0.9 / peak } : mix
    }

    private static func pluck(hertz: Double, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        buffer(pluck(hertz: hertz, sampleRate: format.sampleRate, seconds: 4), format: format)
    }

    /// A string plucked at `hertz` (``PluckedString``), its noise new each
    /// time, as a real string's pluck never sounds quite the same twice.
    private nonisolated static func pluck(
        hertz: Double, sampleRate: Double, seconds: Double
    ) -> [Float] {
        PluckedString.samples(
            hertz: hertz, sampleRate: sampleRate, frames: Int(sampleRate * seconds),
            seed: Int.random(in: 0...Int.max))
    }

    private static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard
            let buffer = AVAudioPCMBuffer(
                pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let data = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for (frame, sample) in samples.enumerated() { data[frame] = sample }
        return buffer
    }
}

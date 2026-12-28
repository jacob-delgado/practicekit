@preconcurrency import AVFoundation

/// Plays a reference pitch for a string: a plucked-string sound made with
/// the Karplus-Strong method, so no recorded audio is needed.
@MainActor
public final class ReferenceTone {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format: AVAudioFormat?
    private let isSilent: Bool

    /// A tone player; `silent` renders nothing audible, for tests.
    /// Nothing is connected until the first sound.
    public init(silent: Bool = false) {
        isSilent = silent
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)
        engine.attach(player)
    }

    /// Plucks a string at `hertz` for two seconds.
    public func pluck(hertz: Double) {
        guard !isSilent, let format, let buffer = Self.pluck(hertz: hertz, format: format) else {
            return
        }
        sound(buffer, format: format)
    }

    /// Strums the strings at `hertz`, lowest first, a little apart, as a
    /// chord: for hearing a chord shape or a change.
    public func strum(hertz: [Double]) {
        guard !hertz.isEmpty else { return }
        play(Self.strum(hertz: hertz, sampleRate: rate))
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
    }

    /// Plays `buffer` in place of whatever was playing.
    private func sound(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat) {
        do {
            try startPlaying(buffer, format: format)
        } catch {
            // Carrying on unheard: the engine refuses the player, or can't
            // start or play, only with no sound device, or with the device
            // gone between the start and the play. No state depends on the
            // tone, but the tuner's reference, a lesson's note, a Quiz ear
            // question or the chord step goes silent, and nothing says so
            // yet (#580); the next sound starts the engine again.
            player.stop()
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

    /// The samples of a strum: each string plucked `spread` seconds after the
    /// one before, mixed and kept within -1 to 1.
    public nonisolated static func strum(
        hertz: [Double], sampleRate: Double, spread: Double = 0.025, seconds: Double = 2
    ) -> [Float] {
        let offset = Int(sampleRate * spread)
        var mix = [Float](repeating: 0, count: Int(sampleRate * seconds) + offset * hertz.count)
        for (index, pitch) in hertz.enumerated() {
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
        buffer(pluck(hertz: hertz, sampleRate: format.sampleRate, seconds: 2), format: format)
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

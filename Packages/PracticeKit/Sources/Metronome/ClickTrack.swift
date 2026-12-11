/// The metronome as it plays: renders clicks sample-accurately into the
/// audio thread's buffers. Rendering never allocates; a settings change takes
/// effect from the next click without losing the beat.
public struct ClickTrack: Sendable {
    /// What the next click is, for the beat lights.
    public struct Position: Equatable, Sendable {
        /// The bar, from 0.
        public let bar: Int
        /// The beat in the bar, from 0.
        public let beat: Int
    }

    private var settings: MetronomeSettings
    /// The count-in bars, fixed when the track starts so a change to the
    /// setting while it plays never shifts the rhythm under the player.
    private let countIn: Int
    private let sounds: ClickSounds
    private var spoken: SpokenWords?
    private let sampleRate: Double
    private var clickIndex = 0
    private var bar = 0
    private var framesUntilClick = 0.0
    private var voice: [Float] = []
    private var voicePosition = 0
    private var voiceGain: Float = 1
    /// The beat of the last click played.
    public private(set) var lastBeat = Position(bar: 0, beat: 0)

    /// A track starting at the first beat.
    public init(
        settings: MetronomeSettings, sounds: ClickSounds, sampleRate: Double,
        spoken: SpokenWords? = nil
    ) {
        self.settings = settings
        countIn = settings.countInBars
        self.sounds = sounds
        self.sampleRate = sampleRate
        self.spoken = spoken
    }

    /// Whether it has the spoken count's words.
    public var hasSpokenWords: Bool { spoken != nil }

    /// Speaks the count with `words` from the next click on, if the sound is
    /// the spoken count. Taking a reference never allocates.
    public mutating func use(_ words: SpokenWords) {
        spoken = words
    }

    /// Plays by `settings` from the next click on.
    public mutating func apply(_ settings: MetronomeSettings) {
        self.settings = settings
    }

    /// Adds the clicks of the next `buffer.count` frames into `buffer`.
    public mutating func render(into buffer: UnsafeMutableBufferPointer<Float>) {
        for frame in buffer.indices {
            if framesUntilClick <= 0 {
                startClick()
                framesUntilClick += framesPerClick()
            }
            framesUntilClick -= 1
            if voicePosition < voice.count {
                buffer[frame] += voice[voicePosition] * settings.volume * voiceGain
                voicePosition += 1
            }
        }
    }

    /// Frames from one click to the next, as the settings space them.
    private func framesPerClick() -> Double {
        sampleRate * 60 / settings.tempoBPM * Double(settings.beatsPerPlayedBeat)
            / Double(settings.playedClicksPerBeat)
    }

    private mutating func startClick() {
        let perBeat = settings.playedClicksPerBeat
        // Counted in clicks a beat; every other beat played counts two.
        let counted = clickIndex * settings.beatsPerPlayedBeat
        let perBar = perBeat * settings.beatsPerBar
        bar = counted / perBar
        let inBar = counted % perBar
        let beat = inBar / perBeat
        let isSubdivision = inBar % perBeat != 0
        clickIndex += 1
        if !isSubdivision { lastBeat = Position(bar: bar, beat: beat) }
        guard let voices = sounds.voices(for: settings.sound) else { return }
        let words = settings.sound == .spoken ? spoken : nil
        let isCountIn = bar < countIn
        guard isCountIn || (settings.afterCountIn == .rhythm && !settings.isGap(bar: bar - countIn))
        else { return }
        let emphasis = isCountIn ? countInEmphasis(ofBeat: beat) : settings.emphasis(ofBeat: beat)
        if isSubdivision {
            guard emphasis != .silent else { return }
            play(words?.word(forBeat: nil) ?? voices.subdivision, gain: words == nil ? 1 : 0.5)
        } else {
            switch emphasis {
            // A word has no pitch to raise: the strong accent's is said as
            // loud as an accent's, and it is "one".
            case .strongAccent: play(words?.word(forBeat: beat) ?? voices.strongAccent, gain: 1)
            case .accent: play(words?.word(forBeat: beat) ?? voices.accent, gain: 1)
            case .normal:
                play(words?.word(forBeat: beat) ?? voices.normal, gain: words == nil ? 1 : 0.8)
            case .silent: return
            }
        }
    }

    /// How a beat of the count-in is played: it sounds, silent in the
    /// rhythm or not, accented on 1 and wherever the bar accents, each
    /// accent as strong as the bar's, so a grouping is counted in as it is
    /// played. With every click of the rhythm too, the count-in only adds
    /// clicks to come in on, never holds one back.
    private func countInEmphasis(ofBeat beat: Int) -> BeatEmphasis {
        switch settings.emphasis(ofBeat: beat) {
        case .strongAccent: .strongAccent
        case .accent: .accent
        case .normal, .silent: beat == 0 ? .accent : .normal
        }
    }

    /// Starts `samples` at this frame; a click's level is in its samples, a
    /// word's in `gain`.
    private mutating func play(_ samples: [Float], gain: Float) {
        voice = samples
        voiceGain = gain
        voicePosition = 0
    }
}

/// The metronome as it plays: renders clicks sample-accurately into the
/// audio thread's buffers. Rendering never allocates; a settings change takes
/// effect from the next click, the bar and beat carrying on: a time
/// signature of another length keeps the bar, and the beat's place in it
/// where the new bar has that beat, else the next bar starts; one that
/// spaces the clicks otherwise (``ClickSpacing``, or clicks a beat) starts
/// at the next beat, and every other beat, from an odd one, waits a beat
/// so it clicks the even ones of each bar, its first among them: in a bar
/// of an odd number of beats, the next bar's first comes a beat after the
/// last.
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
    /// The beat the next click is on, counted from the first, and which
    /// of its clicks it is.
    private var nextBeat = 0
    private var nextPart = 0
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

    /// Whether it is counting in: in its count-in bars, up to the first
    /// beat after them, where what it counts in begins.
    public var isCountingIn: Bool { lastBeat.bar < countIn }

    /// Speaks the count with `words` from the next click on, if the sound is
    /// the spoken count. Taking a reference never allocates.
    public mutating func use(_ words: SpokenWords) {
        spoken = words
    }

    /// Plays by `settings` from the next click on.
    public mutating func apply(_ settings: MetronomeSettings) {
        let before = self.settings
        self.settings = settings
        if before.beatsPerBar != settings.beatsPerBar {
            keepTheBar(countedIn: before.beatsPerBar)
        }
        guard
            before.playedClicksPerBeat != settings.playedClicksPerBeat
                || before.beatsPerPlayedBeat != settings.beatsPerPlayedBeat
        else { return }
        // Mid-beat, on to the next beat, as the old spacing would reach it.
        if nextPart > 0 {
            let partFrames = sampleRate * 60 / before.tempoBPM / Double(before.playedClicksPerBeat)
            framesUntilClick += Double(before.playedClicksPerBeat - nextPart) * partFrames
            nextBeat += 1
            nextPart = 0
        }
        if settings.beatsPerPlayedBeat == 2, !(nextBeat % settings.beatsPerBar).isMultiple(of: 2) {
            framesUntilClick += framesPerBeat
            nextBeat += 1
        }
    }

    /// Counts the next beat, from a bar of `beatsBefore`, in a bar of the
    /// new length, keeping its bar: its place in the bar where the new bar
    /// has it; else the next bar's first, or, with the beat's clicks under
    /// way, the new bar's last, so they end it.
    private mutating func keepTheBar(countedIn beatsBefore: Int) {
        let bar = nextBeat / beatsBefore
        let beat = nextBeat % beatsBefore
        let beats = settings.beatsPerBar
        nextBeat =
            if beat < beats {
                bar * beats + beat
            } else if nextPart > 0 {
                bar * beats + beats - 1
            } else {
                (bar + 1) * beats
            }
    }

    /// Adds the clicks of the next `buffer.count` frames into `buffer`.
    public mutating func render(into buffer: UnsafeMutableBufferPointer<Float>) {
        for frame in buffer.indices {
            if framesUntilClick <= 0 {
                framesUntilClick += startClick()
            }
            framesUntilClick -= 1
            if voicePosition < voice.count {
                buffer[frame] += voice[voicePosition] * settings.volume * voiceGain
                voicePosition += 1
            }
        }
    }

    /// Frames a beat at the tempo.
    private var framesPerBeat: Double { sampleRate * 60 / settings.tempoBPM }

    /// The beats from `beat` of a bar to the next played: every other
    /// beat's next is two on, but never past the next bar's first.
    private func beatsToNextPlayed(from beat: Int) -> Int {
        min(settings.beatsPerPlayedBeat, settings.beatsPerBar - beat)
    }

    /// Plays the next click; returns the frames to the one after it.
    private mutating func startClick() -> Double {
        let bar = nextBeat / settings.beatsPerBar
        let beat = nextBeat % settings.beatsPerBar
        let isSubdivision = nextPart != 0
        let framesPerPart = framesPerBeat / Double(settings.playedClicksPerBeat)
        var framesToNext = framesPerPart
        nextPart += 1
        if nextPart >= settings.playedClicksPerBeat {
            nextPart = 0
            let beats = beatsToNextPlayed(from: beat)
            nextBeat += beats
            framesToNext += Double(beats - 1) * framesPerBeat
        }
        sound(bar: bar, beat: beat, isSubdivision: isSubdivision)
        return framesToNext
    }

    /// Plays the click of `beat` of `bar`, or one of its subdivisions, as
    /// the settings sound it.
    private mutating func sound(bar: Int, beat: Int, isSubdivision: Bool) {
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

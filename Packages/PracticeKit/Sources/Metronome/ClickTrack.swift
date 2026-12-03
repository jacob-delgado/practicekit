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
    private let sounds: ClickSounds
    private let sampleRate: Double
    private var clickIndex = 0
    private var bar = 0
    private var framesUntilClick = 0.0
    private var voice: [Float] = []
    private var voicePosition = 0
    /// The beat of the last click played.
    public private(set) var lastBeat = Position(bar: 0, beat: 0)

    /// A track starting at the first beat.
    public init(settings: MetronomeSettings, sounds: ClickSounds, sampleRate: Double) {
        self.settings = settings
        self.sounds = sounds
        self.sampleRate = sampleRate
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
                buffer[frame] += voice[voicePosition] * settings.volume
                voicePosition += 1
            }
        }
    }

    private func framesPerClick() -> Double {
        sampleRate * 60 / settings.tempo(inBar: bar) / Double(settings.clicksPerBeat)
    }

    private mutating func startClick() {
        let perBar = settings.clicksPerBeat * settings.beatsPerBar
        bar = clickIndex / perBar
        let inBar = clickIndex % perBar
        let beat = inBar / settings.clicksPerBeat
        let isSubdivision = inBar % settings.clicksPerBeat != 0
        clickIndex += 1
        if !isSubdivision { lastBeat = Position(bar: bar, beat: beat) }
        guard !settings.isGap(bar: bar), let voices = sounds.voices(for: settings.sound) else {
            return
        }
        let emphasis = settings.emphasis(ofBeat: beat)
        if isSubdivision {
            guard emphasis != .silent else { return }
            voice = voices.subdivision
        } else {
            switch emphasis {
            case .accent: voice = voices.accent
            case .normal: voice = voices.normal
            case .silent: return
            }
        }
        voicePosition = 0
    }
}

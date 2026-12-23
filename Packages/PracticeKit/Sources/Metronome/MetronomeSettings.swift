/// How a beat is played, the strongest first.
public enum BeatEmphasis: UInt16, CaseIterable, Sendable {
    /// Higher still than an accent, as loud: the bar's first beat where
    /// each group's first is accented, so a player keeps where the bar
    /// begins.
    case strongAccent
    /// Louder and higher: the start of a group.
    case accent
    /// An ordinary beat.
    case normal
    /// Not played.
    case silent

    /// Whether it is an accent, strong or not, which starts a group.
    public var isAccented: Bool { self == .strongAccent || self == .accent }
}

/// A way to set every beat at once.
public enum EmphasisPreset: Hashable, Sendable {
    /// Beat 1 accented, the rest normal.
    case accentOnOne
    /// Every beat the same.
    case allEven
    /// Only the backbeat (2, and 4 in 4/4), the rest silent.
    case backbeat
    /// The first beat of each group accented and the bar's first most,
    /// the rest normal: 7/8 as 2+2+3 accents 3 and 5, and 1 above them.
    case grouped(BeatGrouping)

    /// The grouping it accents, if it is one: the metronome offers those
    /// in a row of their own.
    public var grouping: BeatGrouping? {
        guard case .grouped(let grouping) = self else { return nil }
        return grouping
    }
}

/// The sound of the clicks.
public enum ClickSound: String, CaseIterable, Sendable {
    case click, woodblock, hiHat
    /// A voice counting the beats ("one, two, three, four", "and" between).
    /// Until its words are ready it plays the click.
    case spoken
}

/// Everything the metronome plays by (docs/design.md, *Metronome*). A plain
/// value with no arrays, so the audio thread can copy it without allocating.
public struct MetronomeSettings: Equatable, Sendable {
    /// The slowest and fastest tempos offered, which the click plays a
    /// click a beat: slower, its beats are too far apart to keep time by;
    /// faster, too close to hear apart (``spacing``).
    public static let tempoRange = 30.0...240.0
    /// Every tempo the click keeps true: a song's slowest at a quarter of
    /// its speed, to its fastest at twice.
    public static let clickableTempos = 10.0...480.0

    /// Beats per minute, kept within ``clickableTempos``; in 6/8 a beat is
    /// a dotted quarter. Outside ``tempoRange`` it is kept true, and
    /// clicked as ``spacing`` says.
    public var tempoBPM = 100.0 {
        didSet {
            let clickable = Self.clickableTempos
            tempoBPM = min(max(tempoBPM, clickable.lowerBound), clickable.upperBound)
        }
    }

    /// How the click spaces its clicks at ``tempoBPM``.
    public enum ClickSpacing: Equatable, Sendable {
        /// As set: a click a beat, or each beat divided as chosen.
        case asSet
        /// Below ``tempoRange``, a beat played alone clicks twice, in
        /// eighths, as a click every two seconds or more is too far apart
        /// to keep time by.
        case twiceABeat
        /// Below ``tempoRange`` in 6/8 or 12/8, a beat of a dotted quarter
        /// played alone clicks its three eighths, never two halves of it.
        case threeTimesABeat
        /// Above ``tempoRange``, a click on every other beat, as clicks
        /// closer are too close to hear apart.
        case everyOtherBeat
    }

    /// How the click spaces its clicks at ``tempoBPM``.
    public var spacing: ClickSpacing {
        if tempoBPM > Self.tempoRange.upperBound { return .everyOtherBeat }
        if tempoBPM < Self.tempoRange.lowerBound, clicksPerBeat == 1 {
            return meter.isCompound ? .threeTimesABeat : .twiceABeat
        }
        return .asSet
    }

    /// Clicks each beat played gets, as ``spacing`` plays them.
    public var playedClicksPerBeat: Int {
        switch spacing {
        case .asSet: clicksPerBeat
        case .twiceABeat: 2
        case .threeTimesABeat: 3
        case .everyOtherBeat: 1
        }
    }

    /// Beats from one beat played to the next, as ``spacing`` plays them.
    public var beatsPerPlayedBeat: Int { spacing == .everyOtherBeat ? 2 : 1 }
    /// The time signature.
    public private(set) var meter = Meter(beats: 4, noteValue: 4)
    /// Clicks per beat: in 4/4, 1 the quarters, 2 eighths, 3 triplets, 4
    /// sixteenths; in 6/8, 3 the eighths. The extra clicks are softer.
    public var clicksPerBeat = 1 {
        didSet { clicksPerBeat = min(max(clicksPerBeat, 1), 4) }
    }
    /// The sound.
    public var sound = ClickSound.click
    /// Click volume, 0 to 1.
    public var volume: Float = 0.8
    /// Gap click: bars played, then bars left silent (0 for no gap).
    public var gapBarsOn = 0
    /// Gap click: bars left silent after ``gapBarsOn`` bars.
    public var gapBarsOff = 0
    /// Speed trainer: BPM added after ``trainerCleanRuns`` clean runs in a
    /// row (0 for off). ``MetronomeTrainer`` counts them.
    public var trainerStepBPM = 0
    /// Speed trainer: the clean runs in a row before each step.
    public var trainerCleanRuns = 1 {
        didSet { trainerCleanRuns = max(trainerCleanRuns, 1) }
    }
    /// Speed trainer: the tempo it stops at, one of the person's own
    /// (``tempoRange``).
    public var trainerCapBPM = 160.0 {
        didSet { trainerCapBPM = Self.persons(trainerCapBPM) }
    }
    /// Bars counted in before the rhythm starts: 0, 1 or 2, one unless
    /// changed, so a player has a bar to come in on. Every beat of a
    /// count-in clicks; the gap click counts from after it.
    public var countInBars = 1 {
        didSet { countInBars = min(max(countInBars, 0), 2) }
    }

    /// What plays after the count-in.
    public enum AfterCountIn: Equatable, Sendable {
        /// The rhythm as set.
        case rhythm
        /// Nothing: a lead-in alone, for something that starts after it.
        case silence
    }

    /// What plays after the count-in: the rhythm, unless a lead-in alone.
    public var afterCountIn = AfterCountIn.rhythm
    private var emphasisBits: UInt16 = 0

    /// 4/4 at 100 BPM, accent on 1.
    public init() {
        apply(.accentOnOne)
    }

    /// The most beats a bar counts, each with its own emphasis.
    public static let mostBeatsPerBar = 8

    /// Beats counted in a bar, 1 to ``mostBeatsPerBar``: 2 in 6/8, each
    /// three eighths.
    public var beatsPerBar: Int { min(max(meter.countedBeats, 1), Self.mostBeatsPerBar) }

    /// Changes the time signature, with beat 1 accented. Into 6/8 its
    /// eighths click under the two beats; out of it, the beat alone.
    public mutating func setMeter(_ meter: Meter) {
        if meter.isCompound != self.meter.isCompound {
            clicksPerBeat = meter.isCompound ? 3 : 1
        }
        self.meter = meter
        apply(.accentOnOne)
    }

    /// Whether the bar has a backbeat to click alone: 2/4 and 4/4.
    public var hasBackbeat: Bool {
        meter.noteValue == 4 && (meter.beats == 2 || meter.beats == 4)
    }

    /// How beat `beat` (from 0) is played.
    public func emphasis(ofBeat beat: Int) -> BeatEmphasis {
        BeatEmphasis(rawValue: (emphasisBits >> UInt16(2 * (beat % Self.mostBeatsPerBar))) & 0b11)
            ?? .normal
    }

    /// Sets how beat `beat` (from 0) is played.
    public mutating func setEmphasis(_ emphasis: BeatEmphasis, ofBeat beat: Int) {
        let shift = UInt16(2 * (beat % Self.mostBeatsPerBar))
        emphasisBits = (emphasisBits & ~(0b11 << shift)) | (emphasis.rawValue << shift)
    }

    /// Steps beat `beat` (from 0) on to the next level, as clicking its
    /// light does: each quieter than the last, and silent back to the
    /// strong accent.
    public mutating func cycleEmphasis(ofBeat beat: Int) {
        let next: BeatEmphasis =
            switch emphasis(ofBeat: beat) {
            case .strongAccent: .accent
            case .accent: .normal
            case .normal: .silent
            case .silent: .strongAccent
            }
        setEmphasis(next, ofBeat: beat)
    }

    /// The bar's beats (from 0) in groups, a new one starting on each
    /// accent after the first beat: 7/8 as 2+2+3 is 0..<2, 2..<4 and
    /// 4..<7, and a bar accented only on 1 is one group. The lights leave a
    /// gap between them.
    public var beatGroups: [Range<Int>] {
        let starts = [0] + (1..<beatsPerBar).filter { emphasis(ofBeat: $0).isAccented }
        return zip(starts, starts.dropFirst() + [beatsPerBar]).map { $0..<$1 }
    }

    /// The presets this meter has: the backbeat only where there is one,
    /// and an odd meter's groupings.
    public var presets: [EmphasisPreset] {
        [.accentOnOne, .allEven] + (hasBackbeat ? [.backbeat] : [])
            + meter.groupings.map(EmphasisPreset.grouped)
    }

    /// Sets every beat as `preset` does.
    public mutating func apply(_ preset: EmphasisPreset) {
        for beat in 0..<Self.mostBeatsPerBar {
            let emphasis: BeatEmphasis =
                switch preset {
                case .accentOnOne: beat == 0 ? .accent : .normal
                case .allEven: .normal
                case .backbeat: beat % 2 == 1 ? .normal : .silent
                case .grouped where beat == 0: .strongAccent
                case .grouped(let grouping): grouping.startsGroup(beat) ? .accent : .normal
                }
            setEmphasis(emphasis, ofBeat: beat)
        }
    }

    /// The preset the bar's beats match; nil when they were set by hand.
    public var preset: EmphasisPreset? {
        presets.first { preset in
            var set = self
            set.apply(preset)
            return (0..<beatsPerBar).allSatisfy { set.emphasis(ofBeat: $0) == emphasis(ofBeat: $0) }
        }
    }

    /// Whether bar `bar` (from 0) is a silent bar of the gap click.
    public func isGap(bar: Int) -> Bool {
        guard gapBarsOn > 0, gapBarsOff > 0 else { return false }
        return bar % (gapBarsOn + gapBarsOff) >= gapBarsOn
    }
}

/// A lead-in: the click's count-in, played before something that starts
/// on the bar after it, like a minute of chord changes.
extension MetronomeSettings {
    /// The bars of a lead-in: the count-in chosen, at least one, since a
    /// lead-in is what it is for.
    public var leadInBars: Int { max(countInBars, 1) }

    /// How long a lead-in lasts, in seconds: its bars' counted beats at
    /// the tempo.
    public var leadInSeconds: Double { Double(leadInBars * beatsPerBar) * 60 / tempoBPM }

    /// The lead-in's beat in its bar, from 1, with `secondsLeft` of it
    /// still to play: counted up as the click counts it, never past its
    /// last beat.
    public func leadInBeat(secondsLeft: Double) -> Int {
        let beats = leadInBars * beatsPerBar
        let beatsLeft = Int((secondsLeft * tempoBPM / 60).rounded(.up))
        let played = min(max(beats - beatsLeft, 0), beats - 1)
        return played % beatsPerBar + 1
    }

    /// These settings with the lead-in as their count-in, the rhythm
    /// clicking on after it as set.
    public var leadingIn: MetronomeSettings {
        var settings = self
        settings.countInBars = leadInBars
        return settings
    }

    /// The lead-in alone: its count-in, accented as the bar is, then
    /// silence.
    public var leadInAlone: MetronomeSettings {
        var settings = leadingIn
        settings.afterCountIn = .silence
        return settings
    }
}

/// The person's own tempo: −, +, the slider, Tap and the field set it
/// within ``MetronomeSettings/tempoRange``; only a song's or a step's
/// tempo goes outside it.
extension MetronomeSettings {
    /// − or + by `bpm`, negative for slower: the tempo whole and within
    /// ``tempoRange``. A song's or a step's tempo outside it moves into
    /// it, and never the other way: Faster at 300 BPM keeps 300, rather
    /// than drop to 240.
    public mutating func nudgeTempo(by bpm: Double) {
        tempoBPM = tempo(nudgedBy: bpm)
    }

    /// The tempo − or + by `bpm` moves to (``nudgeTempo(by:)``); the
    /// tempo there is where it can't move that way.
    public func tempo(nudgedBy bpm: Double) -> Double {
        let nudged = Self.persons((tempoBPM + bpm).rounded())
        return (nudged - tempoBPM) * bpm > 0 ? nudged : tempoBPM
    }

    /// The help of − or + by `bpm`, as true as the step: "Click 5 BPM
    /// faster", or, at the edge of the person's tempos, where it goes:
    /// "Click faster, to 30 BPM" from a song's 23.
    public func nudgeHelp(by bpm: Double) -> String {
        let way = bpm < 0 ? "slower" : "faster"
        let nudged = tempo(nudgedBy: bpm)
        guard abs(nudged - tempoBPM) != abs(bpm) else { return "Click \(Int(abs(bpm))) BPM \(way)" }
        return "Click \(way), to \(Int(nudged)) BPM"
    }

    /// A tempo the person tapped or slid to, whole and within
    /// ``tempoRange``.
    public mutating func chooseTempo(_ bpm: Double) {
        tempoBPM = Self.persons(bpm.rounded())
    }

    /// `bpm` within ``tempoRange``.
    static func persons(_ bpm: Double) -> Double {
        min(max(bpm, tempoRange.lowerBound), tempoRange.upperBound)
    }
}

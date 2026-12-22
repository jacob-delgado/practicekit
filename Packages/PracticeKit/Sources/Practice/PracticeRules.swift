import PracticeVocabulary

/// The practice method's numbers (docs/design.md, *The method*). They are
/// data the coach reads, never constants in views, so a teacher's reply or a
/// setting can change them; the count that passes is the method's alone
/// (``PracticeMethod``).
public struct PracticeRules: Equatable, Sendable, Codable {
    /// Clean reps in a row that pass an item: the method's one count,
    /// ``PracticeMethod/cleanInARow``, never set here, so the coach and the
    /// journal's reads count by the same number.
    public var cleanToPass: Int { PracticeMethod.cleanInARow }
    /// Days, once a song holds full speed, with a clean cold run of it at
    /// full speed with the guitar off, before the person can play it: one
    /// could be luck, as one clean rep could.
    public var coldRunDaysToPass = 2
    /// Separate days an item passes at a tempo, or faster, before its
    /// tempo goes up: one day's pass could be a good day.
    public var daysToTempoUp = 2
    /// Misses in a row before the coach offers help.
    public var missesBeforeHelp = 3
    /// Practice days without a faster tempo before the coach says so.
    public var stuckDays = 5
    /// BPM added when an item passes on two separate days: to the click,
    /// and on a song at ``typicalSongBPM`` (``tempoUp(forFullSpeed:)``).
    public var tempoUp = 5
    /// BPM taken off when it falls apart, as ``tempoUp`` is added.
    public var tempoDown = 10
    /// Practice days a week to aim for.
    public var weeklyDays = 5
    /// Weeks in a practice block.
    public var blockWeeks = 12
    /// Clean runs in a row of the part a review's run through slipped in,
    /// looped, before the song is played through once more.
    public var cleanToFixASlip = 3
    /// Reviews of a learned song in a row that stopped before the end,
    /// before it is offered back to Working On.
    public var stopsToMoveBack = 2
    /// A session planned for longer than this many minutes takes breaks.
    public var longSessionMinutes = 30
    /// Minutes of practice before a break.
    public var minutesBeforeBreak = 25
    /// Minutes of the break, off the guitar.
    public var breakMinutes = 5
    /// Whether a long session plans a break; the person can turn it off in
    /// Settings.
    public var takesBreaks = true
    /// Days after a scale passes that the scale step opens with one run of
    /// it from memory, a check: soon after, then further apart, so it is
    /// recalled just as it would start to fade. After the last, it joins
    /// the weekly review.
    public var scaleCheckDays = [1, 3, 7, 21]
    /// Days after a passed scale is missed from memory that it is played
    /// from memory again.
    public var daysToCheckAgainAfterMiss = 2
    /// Misses from memory in a row that put a passed scale back on the
    /// path, to pass its first part again: one miss could be a cold hand.
    public var missesToRelearn = 2

    /// The longest stretch of practice a long session plans between
    /// breaks: its practice is split evenly into stretches no longer than
    /// the practice before a break and the break together.
    public var longestStretchMinutes: Int { minutesBeforeBreak + breakMinutes }

    /// The method's defaults.
    public init() {}

    /// The song tempo the steps' BPM are sized for: on a song, a step is
    /// the same share of its full speed, so 5 up is a small step on a
    /// ballad and on a punk song alike.
    public static let typicalSongBPM = 100

    /// BPM to add after a pass on a song of `fullSpeed` BPM: ``tempoUp``
    /// as a share of it (5% by default); ``tempoUp`` itself to the click,
    /// with no song.
    public func tempoUp(forFullSpeed fullSpeed: Int?) -> Int {
        Self.step(tempoUp, forFullSpeed: fullSpeed)
    }

    /// BPM to take off on a song of `fullSpeed` BPM: ``tempoDown`` as a
    /// share of it (10% by default); ``tempoDown`` itself to the click,
    /// with no song.
    public func tempoDown(forFullSpeed fullSpeed: Int?) -> Int {
        Self.step(tempoDown, forFullSpeed: fullSpeed)
    }

    /// ``tempoDown`` as a share of a song's full speed (10% by default):
    /// how far to slow down a song whose tempo isn't known.
    public var tempoDownShare: Double {
        Double(tempoDown) / Double(Self.typicalSongBPM)
    }

    /// `bpm` at ``typicalSongBPM`` as the same share of `fullSpeed`,
    /// rounded and at least 1.
    private static func step(_ bpm: Int, forFullSpeed fullSpeed: Int?) -> Int {
        guard let fullSpeed else { return bpm }
        let share = Double(bpm * fullSpeed) / Double(typicalSongBPM)
        return max(Int(share.rounded()), 1)
    }
}

/// The practice method's numbers (docs/design.md, *The method*). They are
/// data the coach reads, never constants in views, so a teacher's reply or a
/// setting can change them.
public struct PracticeRules: Equatable, Sendable, Codable {
    /// Clean reps in a row that pass an item.
    public var cleanToPass = 5
    /// Days, once a song holds full speed, with a clean cold run of it at
    /// full speed with the guitar off, before the person can play it: one
    /// could be luck, as one clean rep could.
    public var coldRunDaysToPass = 2
    /// Misses in a row before the coach offers help.
    public var missesBeforeHelp = 3
    /// Practice days without a faster tempo before the coach says so.
    public var stuckDays = 5
    /// BPM added when an item passes on two separate days.
    public var tempoUp = 5
    /// BPM taken off when it falls apart.
    public var tempoDown = 10
    /// Practice days a week to aim for.
    public var weeklyDays = 5
    /// Weeks in a practice block.
    public var blockWeeks = 12
    /// A session planned for longer than this many minutes takes breaks.
    public var longSessionMinutes = 30
    /// Minutes of practice before a break.
    public var minutesBeforeBreak = 25
    /// Minutes of the break, off the guitar.
    public var breakMinutes = 5
    /// Whether a long session plans a break; the person can turn it off in
    /// Settings.
    public var takesBreaks = true

    /// The longest stretch of practice a long session plans between
    /// breaks: its practice is split evenly into stretches no longer than
    /// the practice before a break and the break together.
    public var longestStretchMinutes: Int { minutesBeforeBreak + breakMinutes }

    /// The method's defaults.
    public init() {}
}

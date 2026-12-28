import PracticeVocabulary

/// The song's click bar: how many beats a bar has, so the click accents
/// the first, and which click the accent falls on. A click split in three
/// is a waltz heard once a bar, whose bars are 3 clicks (or 6), never 2
/// or 4: a change of the song's tempo that puts the click on one fits the
/// bar to it, and a change that takes the click off again puts back the
/// bar there was, unless the person has chosen another since.
public struct ClickBar: Equatable, Sendable {
    /// Beats in a bar; at least 1.
    public private(set) var beats: Int
    /// How many clicks after the first played the accent falls, as moved.
    /// Kept as moved while a shorter bar is tried, so the longer one gets
    /// it back; the click plays it within the bar (``accentPlace``).
    public private(set) var accentOffset: Int
    /// The bar a change onto a waltz replaced, to put back.
    private var beforeWaltz: Saved?

    private struct Saved: Equatable, Sendable {
        let beats: Int
        let accentOffset: Int
    }

    /// A bar of `beats`, its accent `accentOffset` clicks after the first.
    /// A bar no click can play, as a damaged file might hold, is 4 with
    /// the accent on the first click.
    public init(beats: Int = 4, accentOffset: Int = 0) {
        let canPlay = beats >= 1
        self.beats = canPlay ? beats : 4
        self.accentOffset = canPlay ? max(accentOffset, 0) : 0
    }

    /// The bar as the song keeps it, for everyone who plays it.
    public init(_ kept: SongBar) {
        self.init(beats: kept.beats, accentOffset: kept.accentOffset)
    }

    /// The bar as the song keeps it: its beats and where the accent falls.
    public var kept: SongBar { SongBar(beats: beats, accentOffset: accentOffset) }

    /// Plays `kept`, the bar the song keeps, as read again. The bar this
    /// one keeps stays as it is, with the bar a change onto a waltz
    /// replaced, to put back; another, chosen elsewhere, replaces both.
    public mutating func adopt(_ kept: SongBar) {
        guard kept != self.kept else { return }
        self = ClickBar(kept)
    }

    /// The click the accent falls on, counting from 1, as the click plays
    /// it: within the bar.
    public var accentPlace: Int { accentOffset % beats + 1 }

    /// The person chose `beats` (at least 1): kept whatever the click's
    /// grid, so a change of tempo off a waltz leaves it.
    public mutating func choose(beats: Int) {
        guard beats >= 1 else { return }
        self.beats = beats
        beforeWaltz = nil
    }

    /// Moves the accent to the next click, around the bar: the first click
    /// played is often not a bar's first beat.
    public mutating func moveAccent() {
        accentOffset = accentPlace % beats
    }

    /// Follows a change of the song's tempo that moves the click from the
    /// `was` grid to `now`: onto a waltz, the bar fits it with the accent
    /// on the first click; off it again, the bar there was comes back.
    public mutating func follow(from was: ClickGrid, to now: ClickGrid) {
        guard was != now else { return }
        if case .split(into: 3) = was, let beforeWaltz {
            (beats, accentOffset) = (beforeWaltz.beats, beforeWaltz.accentOffset)
            self.beforeWaltz = nil
            return
        }
        let fitting = now.beatsInABar(fitting: beats)
        guard fitting != beats else { return }
        beforeWaltz = Saved(beats: beats, accentOffset: accentOffset)
        (beats, accentOffset) = (fitting, 0)
    }
}

extension ClickBar {
    /// Which beat of the bar click `number`, counted from 0 at the first
    /// played, is: 0 the accented one, for the beat lights.
    public func beat(ofClick number: Int) -> Int {
        ((number - accentOffset % beats) % beats + beats) % beats
    }

    /// Whether click `number`, counted from 0 at the first played, starts
    /// a bar of `beats`: every `beats`th, from `accentOffset` around the
    /// bar. Read on the render thread, so it takes plain numbers.
    static func accents(click number: Int, beats: Int, accentOffset: Int) -> Bool {
        let bar = max(beats, 1)
        return number % bar == (accentOffset % bar + bar) % bar
    }
}

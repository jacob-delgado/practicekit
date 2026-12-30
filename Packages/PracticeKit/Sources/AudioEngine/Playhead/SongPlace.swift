import Observation
import PracticeVocabulary

/// Where a song is playing, at the grain each view shows it: the whole
/// seconds a clock counts, the section playing and the rig it calls for,
/// and the line of the lyrics sung.
/// The play position moves about thirty times a second while the song
/// plays, so each of these is stored, and set only as it changes: a view
/// that shows one is drawn again as that changes, not each time the
/// position moves, as one reading a value computed from the position
/// would be, however little of it shows. The player keeps it following
/// the position, the loop, the sections and the lyrics.
@MainActor
@Observable
public final class SongPlace {
    /// The whole seconds played, as a player's clock counts them.
    public private(set) var wholeSeconds = 0
    /// The section playing: inside a loop over a section, that section,
    /// a part's loop the part; elsewhere the innermost there
    /// (``LoopMarker/section(playingAt:in:leeway:)``).
    public private(set) var section: SongSection?
    /// The rig the section playing calls for, when rigs change by section
    /// (``SectionRigs/slot(at:in:)``).
    public private(set) var sectionRig: RigSlot?
    /// The line of the lyrics being sung, when they are timed
    /// (``SongLyrics/lineIndex(at:)``).
    public private(set) var lyricsLine: Int?

    /// The most whole seconds counted: about 68 years, which a `Double`
    /// holds exactly, so a reader converting them back can't trap.
    private static let mostSeconds = Double(Int32.max)

    @ObservationIgnored private var seconds = 0.0
    @ObservationIgnored private var loop = LoopMarker.none
    @ObservationIgnored private var loopLeeway = 0.0
    @ObservationIgnored private var sections = SongSections()
    @ObservationIgnored private var rigs = SectionRigs()
    @ObservationIgnored private var lyrics: SongLyrics?

    /// The song's start, with no loop and no sections.
    public init() {}

    /// Follows the song to `seconds` into it; a position that isn't a
    /// number (`nan`, an infinity) counts as the start.
    public func move(to seconds: Double) {
        self.seconds = seconds.isFinite ? seconds : 0
        settle()
    }

    /// Follows the loop as it is set, changed or cleared, with a bar of
    /// the song where it lies, `leeway` seconds: a loop reaching no
    /// further past a section's edges is that section's.
    public func follow(_ loop: LoopMarker, leeway: Double) {
        self.loop = loop
        loopLeeway = leeway
        settle()
    }

    /// Follows the song's sections, and the rigs they play, as they are
    /// read or changed.
    public func follow(_ sections: SongSections, rigs: SectionRigs) {
        self.sections = sections
        self.rigs = rigs
        settle()
    }

    /// Follows the song's lyrics as they are read, changed or removed.
    public func follow(_ lyrics: SongLyrics?) {
        self.lyrics = lyrics
        settle()
    }

    /// Sets each value from where the song is, assigned whole: one equal
    /// to what it was tells no view (an `@Observable` property of an
    /// `Equatable` type). A value changed in place would tell, equal or
    /// not.
    private func settle() {
        // A position past what a clock reads back, which no song
        // reaches, counts the most it does.
        wholeSeconds = Int(min(max(seconds, 0), Self.mostSeconds).rounded(.down))
        section = loop.section(playingAt: seconds, in: sections, leeway: loopLeeway)
        sectionRig = rigs.slot(at: seconds, in: sections)
        lyricsLine = lyrics?.lineIndex(at: seconds)
    }
}

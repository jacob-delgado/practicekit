import Foundation

/// A day on the tempo chart (docs/design.md, *Progress*), every number
/// named for its hover and its listed values: "5 clean runs in a row at
/// 92 BPM; fastest clean run at 96 BPM; cold run clean at 80 BPM". A bare
/// "92 BPM" didn't say which of the chart's marks it was, and a day
/// without a cold run said nothing about it.
public struct TempoDay: Equatable, Sendable {
    /// The clean runs in a row the line holds.
    public let inARow: Int
    /// The tempo held for them that day; nil on a day without.
    public let heldBPM: Int?
    /// The day's fastest clean run alone; nil on a day without.
    public let fastestBPM: Int?
    /// Whose line it is, and what else it says that day.
    public let line: Line
    /// The song's full speed, which a cold run with the guitar off has to
    /// reach to count toward playing it alone; nil where none is known.
    public let fullSpeedBPM: Int?

    /// Whose line a day is on.
    public enum Line: Equatable, Sendable {
        /// The whole song's, with the day's cold run, which is the whole
        /// song's.
        case wholeSong(coldRun: ColdRunPlayed)
        /// A section's, with the whole song's tempo held behind it that
        /// day; nil on a day without.
        case section(wholeSongBPM: Int?)
    }

    /// A whole song's cold run on a day.
    public enum ColdRunPlayed: Equatable, Sendable {
        /// None that day.
        case none
        /// Played over a section or a loop, so not charted.
        case overPartOfTheSong
        /// Played over the song.
        case played(ColdRunPoint)
    }

    /// A day on `line`, held for `inARow` clean runs at `heldBPM`, with
    /// its fastest clean run alone at `fastestBPM`, of a song whose full
    /// speed is `fullSpeedBPM`.
    public init(
        inARow: Int, heldBPM: Int?, fastestBPM: Int?, line: Line, fullSpeedBPM: Int? = nil
    ) {
        self.inARow = inARow
        self.heldBPM = heldBPM
        self.fastestBPM = fastestBPM
        self.line = line
        self.fullSpeedBPM = fullSpeedBPM
    }

    /// Every number of the day, named, as a sentence; a fastest run no
    /// faster than the line's is left out, as it says nothing the line
    /// doesn't.
    public var said: String {
        let held = heldBPM.map { "\(inARow) clean runs in a row at \($0) BPM" }
        let fastest = fastestBPM.flatMap { bpm in
            bpm > (heldBPM ?? 0) ? "fastest clean run at \(bpm) BPM" : nil
        }
        let sentence = ([held, fastest, besideTheLine].compactMap(\.self)).joined(separator: "; ")
        return sentence.prefix(1).uppercased() + sentence.dropFirst()
    }

    /// What the day says apart from the line: its cold run, or behind a
    /// section's, the whole song's tempo.
    private var besideTheLine: String? {
        switch line {
        case .wholeSong(.none): "no cold run"
        case .wholeSong(.overPartOfTheSong): "cold run played over part of the song"
        case .wholeSong(.played(let point)):
            "cold run \(point.isClean ? "clean" : "not clean") at \(point.bpm) BPM"
                + (point.guitar == .silent ? ", with the song's guitar off" : "")
                + (whyItDoesntCount(point).map { "; \($0)" } ?? "")
        case .section(let wholeSongBPM): wholeSongBPM.map { "the whole song at \($0) BPM" }
        }
    }

    /// Why a clean cold run with the guitar off, drawn as one that counts
    /// toward playing the song alone is, doesn't (``PlayingAlone``); nil
    /// for one that does, or any other.
    private func whyItDoesntCount(_ point: ColdRunPoint) -> String? {
        guard point.isClean, point.guitar == .silent, let fullSpeedBPM else { return nil }
        if point.bpm < fullSpeedBPM { return "doesn't count yet: under full speed" }
        return point.keyShifted ? "doesn't count: Key moved off the band's key" : nil
    }
}

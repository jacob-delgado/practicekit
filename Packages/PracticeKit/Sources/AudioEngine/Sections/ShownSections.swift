import PracticeVocabulary

/// A song's sections as the player shows them: the person's as kept, and
/// each suggestion with its edges on the click's bars as they are now,
/// worked out afresh from its edges as found, never from a copy moved
/// onto other bars (``SongSections/snapSuggestions(to:songSeconds:edgesLateBy:)``).
/// Showing them on other bars keeps nothing, so a bar whose accent is
/// moved, or whose beats are changed, and then set back as it was shows
/// every suggestion where it was.
public struct ShownSections: Equatable, Sendable {
    /// The sections as kept: the person's, and the suggestions with their
    /// edges as found, or as the person last moved them.
    public private(set) var kept: SongSections
    /// The sections as shown: the suggestions on the bars shown on.
    public private(set) var shown: SongSections
    /// Where the bars shown on start, in seconds.
    private var barStarts: [Double] = []
    /// The song's length, in seconds; none known shows each as kept.
    private var songSeconds = 0.0
    /// How late a suggestion's edge may be heard after the change it marks,
    /// in seconds.
    private var edgesLate = 0.0

    /// `kept`, shown as kept until shown on bars.
    public init(_ kept: SongSections = SongSections()) {
        self.kept = kept
        shown = kept
    }

    /// Shows `kept`, the sections as read anew, on the bars shown on.
    public mutating func keep(_ kept: SongSections) {
        self.kept = kept
        showAgain()
    }

    /// Shows the suggestions on `barStarts`, the bars the click counts in
    /// a song `songSeconds` long, each edge on the bar start nearest where
    /// it was heard, up to `late` seconds before: as kept where there are
    /// none.
    public mutating func show(
        onBars barStarts: [Double], songSeconds: Double, edgesLateBy late: Double
    ) {
        (self.barStarts, self.songSeconds, edgesLate) = (barStarts, songSeconds, late)
        showAgain()
    }

    /// Makes `change` to the sections as shown, as the person does, and
    /// keeps what it changed: a section of the person's as changed, and
    /// of a suggestion only an edge `change` moved, or one it left meeting
    /// a section of the person's it saved, moved or said looks right, as
    /// shown. Its other edges stay as kept, so they follow the bars as
    /// before, whatever else of the person's they meet on these bars.
    public mutating func change(_ change: (inout SongSections) -> Void) {
        var changed = shown
        change(&changed)
        let placed = changed.all.filter { section in
            section.isConfirmed
                && !shown.all.contains {
                    $0.id == section.id && $0.isConfirmed && $0.range == section.range
                }
        }
        kept = SongSections(changed.all.map { keptEdges(of: $0, meeting: placed) })
        showAgain()
    }

    /// `section`, as changed, with each edge of a suggestion that was kept
    /// and shown before the change, and that the change left, back as
    /// kept, unless one of `placed`, the person's sections the change
    /// placed, now meets it.
    private func keptEdges(of section: SongSection, meeting placed: [SongSection]) -> SongSection {
        guard !section.isConfirmed,
            let before = kept.all.first(where: { $0.id == section.id && !$0.isConfirmed }),
            let showing = shown.all.first(where: { $0.id == section.id })
        else { return section }
        let edge = { (wasKept: Double, wasShown: Double, now: Double) in
            abs(now - wasShown) > Self.sameEdge || placed.contains { $0.hasEdge(at: now) }
                ? now : wasKept
        }
        var kept = section
        kept.start = edge(before.start, showing.start, section.start)
        kept.end = edge(before.end, showing.end, section.end)
        return kept
    }

    /// How far apart two edges may be and be the same, in seconds: as
    /// near as ``SongSection/hasEdge(at:)`` finds one.
    private static let sameEdge = 0.01

    /// Shows the sections as kept on the bars shown on.
    private mutating func showAgain() {
        shown = kept
        shown.snapSuggestions(to: barStarts, songSeconds: songSeconds, edgesLateBy: edgesLate)
    }
}

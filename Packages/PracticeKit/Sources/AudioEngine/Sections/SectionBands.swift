import CoreGraphics
import Foundation
import PracticeVocabulary

/// Where the strip draws a section's band and its name: on its row, at
/// its place in the song, the narrowest band's length at least where its
/// neighbors can give it that, clipped where the next band on the row
/// starts, with its name inside it, beside it where it is too short, or
/// cut to a letter or two where there's no room beside either.
public struct BandPlace: Equatable, Sendable {
    /// Where the name goes.
    public enum Name: Equatable, Sendable {
        /// Inside the band: the whole title where it fits, else as much of
        /// it as reads ("Into Ch…").
        case inside(String)
        /// Its letters inside the band ("IC"), where no more fits.
        case letters(String)
        /// Beside the band, after it, in a flag `width` wide that the band
        /// runs on into, so the two read as one.
        case after(String, width: CGFloat)
        /// Beside the band, before it, in a flag `width` wide.
        case before(String, width: CGFloat)
    }

    /// Its row, from the top.
    public let row: Int
    /// Where the band starts.
    public let x: CGFloat
    /// How long the band is drawn: as the section lasts, a narrowest band's
    /// length at least, up to the next band's start on its row.
    public let length: CGFloat
    /// Where its name goes.
    public let name: Name

    /// Where the drawing starts: its name's flag's start, where the name
    /// goes before the band.
    public var drawnX: CGFloat {
        if case .before(_, let width) = name { return x - width }
        return x
    }
}

/// What a band says: its section's name, which a narrow band cuts first,
/// then what follows it, kept whole, a suggestion's "?" and the rig it
/// plays (" · Rig B"), the rig kept in its letters too ("So·B").
public struct BandTitle: Equatable, Sendable {
    /// The section's name.
    public let name: String
    /// What follows the name, never cut: "?", " · Rig B", or nothing.
    public let kept: String
    /// What a band's letters keep: the rig's, "·B", or nothing.
    public let keptInLetters: String

    /// `name`, then `kept`, with `keptInLetters` after a band's letters.
    public init(name: String, kept: String = "", keptInLetters: String = "") {
        self.name = name
        self.kept = kept
        self.keptInLetters = keptInLetters
    }

    /// The whole title, as a band that fits it says it.
    public var whole: String { name + kept }
}

/// How the strip lays its bands out (``BandPlace``).
public enum SectionBands {
    /// The narrowest a band is drawn where its row has room, or its
    /// neighbors can give it that: past the 20 points a control needs.
    public static let narrowestBand: CGFloat = 24
    /// The room a name has each side, inside its band or its flag.
    public static let namePadding: CGFloat = 6
    /// The room a band's letters have each side: clear of its outline,
    /// which a playing band draws 2 points wide across its edge.
    public static let lettersPadding: CGFloat = 4
    /// The gap kept between a name beside its band and the band next to
    /// it, so a name cut short never meets the next band's outline.
    private static let gap: CGFloat = 10

    /// Where each section of `rows` is drawn on a strip `width` wide for a
    /// song `duration` seconds long, by its identity, each named by
    /// `title`, a text `measure` points wide as a band draws it.
    public static func placing(
        _ rows: [[SongSection]], width: CGFloat, duration: Double,
        title: (SongSection) -> BandTitle, measure: (String) -> CGFloat
    ) -> [SectionID: BandPlace] {
        let scale = width / max(duration, 1)
        var placed: [SectionID: BandPlace] = [:]
        for (index, row) in rows.enumerated() {
            let starts = drawnStarts(of: row, scale: scale, width: width)
            var taken: CGFloat = 0
            for (position, section) in row.enumerated() {
                let x = starts[position]
                let next = position + 1 < row.count ? starts[position + 1] : width
                let length = min(max(scale * section.end - x, narrowestBand), next - x)
                let name = naming(
                    section, titled: title(section), length: length,
                    room: (before: x - taken - gap, after: next - x - length - gap),
                    measure: measure)
                let place = BandPlace(row: index, x: x, length: max(length, 0), name: name)
                taken = place.drawnX + drawnLength(of: place)
                placed[section.id] = place
            }
        }
        return placed
    }

    /// Where each band of `row` starts on a strip `width` wide, `scale`
    /// points a second: where its section does, but after a band shorter
    /// than the narrowest, as late as that keeps it the narrowest's length,
    /// and at the strip's end as early; a band moved gives up no more than
    /// it has past the narrowest's length, and the band before one moved
    /// earlier no more than that either.
    private static func drawnStarts(
        of row: [SongSection], scale: CGFloat, width: CGFloat
    ) -> [CGFloat] {
        var starts: [CGFloat] = []
        for section in row {
            let start = scale * section.start
            let spare = max(scale * section.end - start - narrowestBand, 0)
            let earliest = starts.last.map { $0 + narrowestBand } ?? start
            starts.append(start + min(max(earliest - start, 0), spare))
        }
        guard let last = starts.indices.last else { return starts }
        let lowest = last > 0 ? starts[last - 1] + narrowestBand : 0
        let short = narrowestBand - (width - starts[last])
        starts[last] -= min(max(short, 0), max(starts[last] - lowest, 0))
        return starts
    }

    /// How long `place` is drawn, its name's flag too.
    private static func drawnLength(of place: BandPlace) -> CGFloat {
        switch place.name {
        case .inside, .letters: place.length
        case .after(_, let width), .before(_, let width): place.length + width
        }
    }

    /// Where `section`'s name, `title`, goes on a band `length` long with
    /// room `before` and `after` it on its row: inside where it fits; else
    /// beside it, after it rather than before; else its name cut short
    /// where that still reads, what follows it whole ("Into Ch…",
    /// "Gui… · Rig B"), inside or on the roomier side; else its letters
    /// inside ("IC", "So·B"), never "…" alone. The help tag and VoiceOver
    /// say it whole.
    private static func naming(
        _ section: SongSection, titled title: BandTitle, length: CGFloat,
        room: (before: CGFloat, after: CGFloat), measure: (String) -> CGFloat
    ) -> BandPlace.Name {
        let (before, after) = room
        let said = title.whole
        let whole = measure(said) + 2 * namePadding
        if whole <= length { return .inside(said) }
        if whole <= after { return .after(said, width: whole) }
        if whole <= before { return .before(said, width: whole) }
        let shortest = measure(String(title.name.prefix(3)) + "…" + title.kept) + 2 * namePadding
        if length >= shortest { return .inside(said) }
        if after >= shortest, after >= before { return .after(said, width: after) }
        if before >= shortest { return .before(said, width: before) }
        return .letters(
            letters(
                of: section, keeping: title.keptInLetters,
                fitting: length - 2 * lettersPadding, measure: measure))
    }

    /// A section's name in as many letters as `room` holds: its first
    /// three letters or more ("Int…"), else the initials of a name of
    /// words ("IC" for Into Chorus), else its first two ("In…"), a name
    /// cut short saying so where "…" fits, as "In" and "Int" read as
    /// words; its first letter or two bare where it doesn't. The rig it
    /// plays is kept after them ("So·B", "S·B"), marking them short; else
    /// "?" follows a suggestion's where it fits too with two letters or
    /// more, the dashes saying it otherwise, as "I?" reads as the I chord.
    /// Its first letter, clipped, where none fits, so no band is blank.
    private static func letters(
        of section: SongSection, keeping rig: String, fitting room: CGFloat,
        measure: (String) -> CGFloat
    ) -> String {
        let name = section.name
        let words = name.split(separator: " ")
        let initials = words.count > 1 ? [String(words.compactMap(\.first))] : []
        let starts = (1...max(name.count, 1)).reversed().map {
            String(name.prefix($0)).trimmingCharacters(in: .whitespaces)
        }
        let cut = { (start: String) in start == name || !rig.isEmpty ? start : start + "…" }
        let saidCut =
            starts.filter { $0.count >= 3 }.map(cut) + initials
            + starts.filter { $0.count == 2 }.map(cut)
        let bare = starts.filter { $0.count >= 3 } + starts.filter { $0.count < 3 }
        let shortened = saidCut + bare.filter { !saidCut.contains($0) }
        let kept =
            rig.isEmpty
            ? (section.isConfirmed ? [] : shortened.filter { $0.count > 1 }.map { $0 + "?" })
                + shortened
            : shortened.map { $0 + rig }
        return kept.first { measure($0) <= room } ?? String(name.prefix(1)) + rig
    }
}

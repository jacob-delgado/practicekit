import AppKit
import PracticeVocabulary

/// Where the strip draws a section's band and its name: on its row, at
/// its place in the song, clipped where the next band on the row starts,
/// with its name inside it, beside it where it is too short, or cut to a
/// letter or two where there's no room beside either.
struct BandPlace: Equatable {
    /// Where the name goes.
    enum Name: Equatable {
        /// Inside the band: the whole title where it fits, else as much of
        /// it as reads ("Into Ch…").
        case inside(String)
        /// Its letters inside the band ("IC"), where no more fits.
        case letters(String)
        /// Beside the band, after or before it, in a flag `width` wide that
        /// the band runs on into, so the two read as one.
        case after(String, width: CGFloat)
        case before(String, width: CGFloat)
    }

    /// Its row, from the top.
    let row: Int
    /// Where the band starts.
    let x: CGFloat
    /// How long the band is drawn: as the section lasts, a narrowest band's
    /// length at least, up to the next band's start on its row.
    let length: CGFloat
    let name: Name

    /// Where the drawing starts: its name's flag's start, where the name
    /// goes before the band.
    var drawnX: CGFloat {
        if case .before(_, let width) = name { return x - width }
        return x
    }
}

/// How the strip lays its bands out (``BandPlace``).
enum SectionBands {
    /// The narrowest a band is drawn where its row has room.
    static let narrowestBand: CGFloat = 24
    /// The room a name has each side, inside its band or its flag.
    static let namePadding: CGFloat = 6
    /// The room a band's letters have each side.
    static let lettersPadding: CGFloat = 3
    /// The gap kept between a name beside its band and the band next to
    /// it, so a name cut short never meets the next band's outline.
    private static let gap: CGFloat = 10

    /// Where each section of `rows` is drawn on a strip `width` wide for a
    /// song `duration` seconds long, by its identity, each named by
    /// `title` (``SectionStrip/title(of:rigSlot:)``).
    static func placing(
        _ rows: [[SongSection]], width: CGFloat, duration: Double,
        title: (SongSection) -> String
    ) -> [SectionID: BandPlace] {
        let scale = width / max(duration, 1)
        var placed: [SectionID: BandPlace] = [:]
        for (index, row) in rows.enumerated() {
            var taken: CGFloat = 0
            for (position, section) in row.enumerated() {
                let x = scale * section.start
                let next = position + 1 < row.count ? scale * row[position + 1].start : width
                let length = min(
                    max(scale * (section.end - section.start), narrowestBand), next - x)
                let name = naming(
                    section, titled: title(section), length: length,
                    before: x - taken - gap, after: next - x - length - gap)
                let place = BandPlace(row: index, x: x, length: max(length, 0), name: name)
                taken = place.drawnX + drawnLength(of: place)
                placed[section.id] = place
            }
        }
        return placed
    }

    /// How long `place` is drawn, its name's flag too.
    static func drawnLength(of place: BandPlace) -> CGFloat {
        switch place.name {
        case .inside, .letters: place.length
        case .after(_, let width), .before(_, let width): place.length + width
        }
    }

    /// Where `section`'s name, `title`, goes on a band `length` long with
    /// room `before` and `after` it on its row: inside where it fits; else
    /// beside it, after it rather than before; else cut short where that
    /// still reads ("Into Ch…"), inside or on the roomier side; else its
    /// letters inside ("IC"), never "…" alone. The help tag and VoiceOver
    /// say it whole.
    private static func naming(
        _ section: SongSection, titled title: String, length: CGFloat, before: CGFloat,
        after: CGFloat
    ) -> BandPlace.Name {
        let whole = width(of: title) + 2 * namePadding
        if whole <= length { return .inside(title) }
        if whole <= after { return .after(title, width: whole) }
        if whole <= before { return .before(title, width: whole) }
        let shortest = width(of: String(title.prefix(3)) + "…") + 2 * namePadding
        if length >= shortest { return .inside(title) }
        if after >= shortest, after >= before { return .after(title, width: after) }
        if before >= shortest { return .before(title, width: before) }
        return .letters(letters(of: section, fitting: length - 2 * lettersPadding))
    }

    /// A section's name in as many letters as `room` holds, "?" after a
    /// suggestion's where it fits too, the dashes saying it otherwise: its
    /// first three letters or more ("Int"), else the initials of a name of
    /// words ("IC" for Into Chorus), else its first letter or two ("Be");
    /// nothing where no letter fits.
    static func letters(of section: SongSection, fitting room: CGFloat) -> String {
        let words = section.name.split(separator: " ")
        let initials = words.count > 1 ? String(words.compactMap(\.first)) : nil
        let starts = (1...max(section.name.count, 1)).reversed().map {
            String(section.name.prefix($0)).trimmingCharacters(in: .whitespaces)
        }
        let shortened =
            starts.filter { $0.count >= 3 } + [initials].compactMap(\.self)
            + starts.filter { $0.count < 3 }
        let marks = section.isConfirmed ? [""] : ["?", ""]
        return marks.flatMap { mark in shortened.map { $0 + mark } }
            .first { width(of: $0) <= room } ?? ""
    }

    /// How wide `text` is drawn in a band, at its widest, as the section
    /// playing. Measured with AppKit's font for the callout style the
    /// band sets, before layout: where the name goes decides what is
    /// drawn, and SwiftUI measures a text only once it's laid out.
    private static func width(of text: String) -> CGFloat {
        let size = NSFont.preferredFont(forTextStyle: .callout).pointSize
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        return (text as NSString).size(withAttributes: [.font: font]).width.rounded(.up)
    }
}

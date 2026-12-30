import AppKit
import Practice
import SwiftUI
import Theory

/// A guitar neck seen from the player: high E at the top, frets left to
/// right, the strings named at the left (E A D G B e, low to high), with a
/// dot for each fretted note and the finger number inside it, a bar for a
/// finger laid across strings, and a cross on a string a chord leaves
/// unplayed.
struct FretboardView: View {
    let notes: [FretNote]
    /// More of the scale, drawn faded for reference.
    var faded: [FretNote] = []
    /// What the faded notes are, for the key.
    var fadedAre = FretboardKey.Faded.restOfTheScale
    /// The frets drawn; the first is the fret line left of the first space.
    /// Nil draws enough for the notes: from the nut when they reach down to
    /// fret 5.
    var frets: ClosedRange<Int>?
    /// Strings a chord leaves unplayed, crossed where an open string's ring
    /// would be.
    var muted: Set<Int> = []
    /// Fingers laid flat across strings, each drawn as one bar with its
    /// finger once, as a chord box draws a barre; `notes` are then the
    /// dots beside them (`Voicing.dotsBesideTheBarres`).
    var barres: [Voicing.Barre] = []
    /// What VoiceOver reads for the whole board.
    let summary: String
    /// Text drawn in a note instead of its finger ("G", "5"), by
    /// "string-fret".
    var labels: [String: String] = [:]
    /// Notes drawn as a diamond, by "string-fret": the notes that make a
    /// mode.
    var marked: Set<String> = []
    /// What the diamonds mark, for the key: the mode's changed notes and
    /// what they change ("F (♭7): the note that turns G major into G
    /// Mixolydian"), which "the note that makes the mode" didn't say.
    var markedAre: String?
    /// What a fret left blank is, for the key, where the board draws only
    /// some notes and a beginner would ask: lesson 1's sharps and flats.
    var blanksAre: String?
    /// Notes drawn as a square, by "string-fret": what a mode adds to a
    /// pentatonic.
    var squared: Set<String> = []
    /// What the squares are, for the key: "Not in G major pentatonic:
    /// added by G Mixolydian".
    var addedAre: String?
    /// Notes whose finger is ringed by dashes, by "string-fret": the one
    /// that lifts a little off its fret, then goes back down, as the
    /// independence warm-up has one do while the rest stay down.
    var lifted: Set<String> = []
    /// Whether a key under the board says what its marks mean.
    var showsKey = false
    /// How the strings are named at the left.
    var stringNames = StringNames.letters
    /// What the bright notes are, for the key, where the board picks some
    /// out from the faded rest: "Bright: the chord's notes, to land on".
    /// Nil where every note is the scale's.
    var litAre: String?
    /// Called with the note under a click, to play it.
    var play: ((FretNote) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            board
            if showsKey, !keyMarks.isEmpty { FretboardKey(marks: keyMarks) }
        }
    }

    /// The marks the board shows, for its key: the finger only where a
    /// dot shows its finger rather than a name.
    private var keyMarks: [FretboardKey.Mark] {
        let showsFingers = notes.contains {
            $0.finger != nil && labels["\($0.string)-\($0.fret)"] == nil
        }
        // A played open string, and apart from it a faded one: outside a
        // closed box, one of the faded notes, which aren't played here.
        let drawsOpenStrings = shownFrets.contains(0) && notes.contains { $0.fret == 0 }
        let fadesOpenStrings = shownFrets.contains(0) && faded.contains { $0.fret == 0 }
        let shown: [FretboardKey.Mark?] = [
            notes.contains(where: \.isRoot) ? .home : nil,
            showsFingers ? .finger : nil,
            lifted.isEmpty ? nil : .lifted,
            marked.isEmpty
                ? nil : .diamond(markedAre ?? "The note that makes the mode"),
            squared.isEmpty
                ? nil : .added(addedAre ?? "Not in the pentatonic: the notes the full scale adds"),
            litAre.map(FretboardKey.Mark.lit),
            blanksAre.map(FretboardKey.Mark.blank),
            drawsOpenStrings ? .openString : nil,
            faded.isEmpty ? nil : .faded(fadedAre, withOpenStrings: fadesOpenStrings),
            play == nil ? nil : .playable,
        ]
        return shown.compactMap { $0 }
    }

    /// The frets drawn: those asked for, or enough for the notes and bars.
    private var shownFrets: ClosedRange<Int> {
        frets ?? FretboardLayout.frets(showing: notes + underTheBarres)
    }

    /// Each string a bar lies on, at its fret, numbered as the neck
    /// numbers strings (a barre counts from the low E as 0).
    private var underTheBarres: [FretNote] {
        barres.flatMap { barre in
            barre.strings.map { FretNote(string: 6 - $0, fret: barre.fret, finger: nil) }
        }
    }

    private func neckLayout(_ size: CGSize) -> FretboardLayout {
        FretboardLayout(size: size, frets: shownFrets, muted: muted)
    }

    private var board: some View {
        Canvas { context, size in
            let layout = neckLayout(size)
            drawNeck(in: &context, layout)
            drawStringNames(in: &context, layout)
            for note in faded where shownFrets.contains(note.fret) {
                drawNote(note, in: &context, layout, as: .faded)
            }
            for barre in barres where shownFrets.contains(barre.fret) {
                drawBarre(barre, in: &context, layout)
            }
            for note in notes where shownFrets.contains(note.fret) {
                drawNote(note, in: &context, layout, as: .shown)
            }
            for string in muted { drawMuted(string, in: &context, layout) }
        }
        .overlay {
            if play != nil {
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            if let note = neckLayout(geometry.size).note(
                                at: location, shown: notes, faded: faded)
                            {
                                play?(note)
                            }
                        }
                }
            }
        }
        // No lower than the height whose string gap holds an 8-point dot
        // beside a home note's ring (FretboardLayout.smallestRadius); at
        // 160 it fell to 7.4.
        .frame(minHeight: 168, idealHeight: 200)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(summary)
    }

    /// How the strings are named at the neck's left end.
    enum StringNames {
        /// E A D G B e, as tab names them.
        case letters
        /// 6 to 1, the low E string the 6th, as a card asks about the open
        /// strings without giving their notes away.
        case numbers
    }

    private func drawNeck(in context: inout GraphicsContext, _ layout: FretboardLayout) {
        let frets = layout.frets
        let neck = CGRect(
            x: layout.x(fretLine: frets.lowerBound), y: layout.y(string: 1),
            width: layout.x(fretLine: frets.upperBound) - layout.x(fretLine: frets.lowerBound),
            height: layout.y(string: 6) - layout.y(string: 1))
        context.fill(Path(neck), with: Self.neckTint)
        for fret in frets {
            var line = Path()
            line.move(to: CGPoint(x: layout.x(fretLine: fret), y: neck.minY))
            line.addLine(to: CGPoint(x: layout.x(fretLine: fret), y: neck.maxY))
            // Fret 0's line is the nut, heavier than a fret wire as on a chart.
            let isNut = fret == 0
            context.stroke(
                line, with: .color(isNut ? .primary : .secondary), lineWidth: isNut ? 5 : 1.5)
            if fret > frets.lowerBound {
                context.draw(
                    Text("\(fret)").font(.caption).foregroundStyle(.secondary),
                    at: CGPoint(x: layout.x(space: fret), y: neck.maxY + layout.bottom * 0.7))
            }
        }
        let shownHere = (notes + underTheBarres).filter { frets.contains($0.fret) }
        let fadedHere = faded.filter { frets.contains($0.fret) }
        let radius = layout.inlayRadius
        for inlay in layout.inlays(clearOf: shownHere, faded: fadedHere) {
            let dot = CGRect(
                x: inlay.x - radius, y: inlay.y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dot), with: .color(.secondary.opacity(0.4)))
        }
        for string in 1...6 {
            var line = Path()
            line.move(to: CGPoint(x: neck.minX, y: layout.y(string: string)))
            line.addLine(to: CGPoint(x: neck.maxX, y: layout.y(string: string)))
            context.stroke(
                line, with: .color(.primary.opacity(0.6)), lineWidth: 0.8 + CGFloat(string) * 0.25)
        }
    }

    /// Each string's name at its left end: as tab names them, E A D G B e
    /// from the low string up, or by number where a letter would answer a
    /// card; in the label color, as a beginner tells e from E by it, where
    /// the secondary gray measured 4.0:1.
    private func drawStringNames(in context: inout GraphicsContext, _ layout: FretboardLayout) {
        for string in 1...6 {
            let name = stringNames == .letters ? Fretboard.stringName(string) : "\(string)"
            context.draw(
                Text(name).font(.caption).foregroundStyle(.primary),
                at: CGPoint(x: layout.stringNameX, y: layout.y(string: string)))
        }
    }

    private static func diamond(around center: CGPoint, radius: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: center.x, y: center.y - radius))
            path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
            path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
            path.addLine(to: CGPoint(x: center.x - radius, y: center.y))
            path.closeSubpath()
        }
    }

    /// The dashed ring round the finger that lifts, on the board's own
    /// background, which the string stops at.
    private func drawLiftingRing(
        around center: CGPoint, radius: CGFloat, color: Color, in context: inout GraphicsContext
    ) {
        let ring = radius * FretboardLayout.homeRing
        let halo = Path(
            ellipseIn: CGRect(
                x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2))
        context.fill(halo, with: .style(.background))
        context.fill(halo, with: Self.neckTint)
        context.stroke(
            halo, with: .color(color), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
    }

    private func drawNote(
        _ note: FretNote, in context: inout GraphicsContext, _ layout: FretboardLayout,
        as dot: FretboardLayout.Dot
    ) {
        let radius = layout.radius(of: dot)
        let center = layout.center(of: note, as: dot)
        let faded = dot == .faded
        let dot = CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let place = "\(note.string)-\(note.fret)"
        let isMarked = marked.contains(place)
        let isLifted = lifted.contains(place)
        let color = note.isRoot ? Self.home : isMarked ? .purple : context.environment.markAccent
        // The accent is the person's, and yellow measures about 1.3:1 on
        // the board, so an accent mark is outlined in the label color: a
        // faded dot in the secondary one, which keeps it faded beside the
        // dots played, and a played dot, an open string's ring and a
        // lifting finger's dashed ring in the primary one.
        let isAccent = !note.isRoot && !isMarked
        // The note that makes the mode is a diamond, so its shape says it as
        // well as its color.
        let shape =
            isMarked
            ? Self.diamond(around: center, radius: radius * 1.2)
            : squared.contains(place)
                ? Path(roundedRect: dot, cornerRadius: radius * 0.3) : Path(ellipseIn: dot)
        // A faded note, an open string's too, is a pale dot with a thin
        // outline, where a pale fill alone measured under 2:1 against the
        // board, and unlike a played open string's empty ring, which it
        // read as. An accent dot's outline, the secondary label color,
        // measured 3.7:1 light and 5.1:1 dark at its darkest pixel, 3.4:1
        // and 4.4:1 where it meets the fill: little over the 3:1 a mark
        // needs, so never thinner or fainter.
        if faded {
            context.fill(shape, with: .color(color.opacity(Self.fadedFill)))
            context.stroke(
                shape, with: isAccent ? .color(.secondary) : .color(color), lineWidth: 1)
        } else if note.fret == 0 {
            context.stroke(shape, with: isAccent ? .color(.primary) : .color(color), lineWidth: 2)
        } else {
            if isLifted {
                // Down like the rest, as the exercise starts.
                drawLiftingRing(
                    around: center, radius: radius, color: isAccent ? .primary : color,
                    in: &context)
            }
            context.fill(shape, with: .color(color))
            if isAccent { context.edgeInLabelColor(shape) }
        }
        // Home is ringed, so its shape says it as well as its color.
        if note.isRoot {
            let ring = radius * FretboardLayout.homeRing
            context.stroke(
                Path(
                    ellipseIn: CGRect(
                        x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)),
                with: .color(color), lineWidth: faded ? 1 : 1.5)
        }
        if let text = labels["\(note.string)-\(note.fret)"] ?? note.finger.map(String.init), !faded
        {
            context.draw(
                Text(text).font(
                    .system(
                        size: FretboardLayout.labelSize(characters: text.count, radius: radius),
                        weight: .semibold)
                )
                .foregroundStyle(
                    note.fret == 0 ? .primary : Self.ink(on: color, in: context.environment)),
                at: center)
        }
    }
}

/// What a chord's shape adds to the board: its muted strings and its
/// barres.
extension FretboardView {
    /// A cross where a muted string's open ring would be, as a chord chart
    /// marks a string not played.
    private func drawMuted(
        _ string: Int, in context: inout GraphicsContext, _ layout: FretboardLayout
    ) {
        let center = layout.mutedMark(on: string)
        let arm = layout.radius(of: .shown) * 0.6
        var cross = Path()
        cross.move(to: CGPoint(x: center.x - arm, y: center.y - arm))
        cross.addLine(to: CGPoint(x: center.x + arm, y: center.y + arm))
        cross.move(to: CGPoint(x: center.x - arm, y: center.y + arm))
        cross.addLine(to: CGPoint(x: center.x + arm, y: center.y - arm))
        context.stroke(
            cross, with: .color(.primary), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    /// One bar across the strings a finger lays flat on, its finger at the
    /// low string's end, as a chord box draws a barre.
    private func drawBarre(
        _ barre: Voicing.Barre, in context: inout GraphicsContext, _ layout: FretboardLayout
    ) {
        let radius = layout.radius(of: .shown)
        let low = layout.center(
            of: FretNote(string: 6 - barre.strings.lowerBound, fret: barre.fret, finger: nil),
            as: .shown)
        let high = layout.center(
            of: FretNote(string: 6 - barre.strings.upperBound, fret: barre.fret, finger: nil),
            as: .shown)
        let bar = CGRect(
            x: low.x - radius, y: high.y - radius, width: radius * 2,
            height: low.y - high.y + radius * 2)
        let shape = Path(roundedRect: bar, cornerRadius: radius)
        let accent = context.environment.markAccent
        context.fill(shape, with: .color(accent))
        // Edged in the label color, so the strings it lies across show
        // whatever accent the person chose (``drawNote``).
        context.edgeInLabelColor(shape)
        context.draw(
            Text("\(barre.finger)")
                .font(
                    .system(
                        size: FretboardLayout.labelSize(characters: 1, radius: radius),
                        weight: .semibold)
                )
                .foregroundStyle(Self.ink(on: accent, in: context.environment)),
            at: low)
    }
}

/// A digit's color on a dot filled with `fill`, resolved as it is drawn,
/// so a view outside a canvas reads only the environment it draws in, not
/// the whole of it, which would redraw it on any change there.
struct DotInkStyle: ShapeStyle {
    let fill: Color

    func resolve(in environment: EnvironmentValues) -> Color {
        FretboardView.ink(on: fill, in: environment)
    }
}

extension FretboardView {
    /// A digit's color on a dot filled with `fill`, as `environment` draws
    /// it: black or white, whichever reads better (``DotInk``). An open
    /// string's ring is empty, so its digit is in the text color instead.
    nonisolated static func ink(on fill: Color, in environment: EnvironmentValues) -> Color {
        let drawn = fill.resolve(in: environment)
        let ink = DotInk(
            onLinearRed: Double(drawn.linearRed), green: Double(drawn.linearGreen),
            blue: Double(drawn.linearBlue))
        return switch ink {
        case .dark: .black
        case .light: .white
        }
    }

    /// How much of its color a faded note's dot is filled with.
    static let fadedFill = 0.25

    /// The neck's own shade, over the window's background.
    private static let neckTint = GraphicsContext.Shading.color(.secondary.opacity(0.08))

    /// Home's orange: the system's in the dark appearance; darker in the
    /// light one, where the system's measured 2.1:1 against the board, under
    /// the 3:1 a mark needs.
    static let home = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? .systemOrange
                // The light appearance's own orange: the system's fails the
                // 3:1 a mark needs there (App/CLAUDE.md, SF Symbols and
                // system colors).
                // swiftlint:disable:next system_colors_only
                : NSColor(srgbRed: 0.76, green: 0.37, blue: 0, alpha: 1)
        })
}

/// A minor pentatonic's first box on the whole neck, the rest of the
/// scale faded.
@MainActor
private func boxOne() -> some View {
    let notes = Fretboard.notes(
        of: Scale(key: PitchClass(9), type: .minorPentatonic), in: .number(1))
    return FretboardView(
        notes: notes.inPosition, faded: notes.outside, frets: 0...Fretboard.lastFret,
        summary: "Fretboard: A minor pentatonic, box 1"
    )
    .frame(width: 852)
    .padding()
}

#Preview("A minor pentatonic, box 1, the rest faded") {
    boxOne()
}

#Preview("A minor pentatonic, box 1, a yellow accent") {
    boxOne().markAccent(.yellow)
}

#Preview("A minor pentatonic, box 1, a graphite accent") {
    boxOne().markAccent(.gray)
}

#Preview("G Mixolydian, the note that makes it a diamond") {
    let notes = Fretboard.notes(of: Scale(key: PitchClass(7), type: .mixolydian), in: .open)
    let fNatural = notes.inPosition.filter {
        Fretboard.pitch(string: $0.string, fret: $0.fret) == PitchClass(5)
    }
    return FretboardView(
        notes: notes.inPosition, frets: 0...5, summary: "Fretboard: G Mixolydian, open position",
        marked: Set(fNatural.map { "\($0.string)-\($0.fret)" })
    )
    .frame(width: 620)
    .padding()
}

#Preview("A warm-up's fingers on one string") {
    FretboardView(
        notes: (1...4).map { FretNote(string: 3, fret: $0 + 4, finger: $0) },
        summary: "Fretboard: fingers 1 to 4 on frets 5 to 8 of the G string"
    )
    .frame(width: 672)
    .padding()
}

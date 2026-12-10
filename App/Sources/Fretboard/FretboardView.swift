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
    /// How many notes the diamonds mark, for the key: a mode's changed
    /// notes, one but for Locrian's two.
    var modeNotes = 1
    /// Notes drawn as a square, by "string-fret": what a mode adds to a
    /// pentatonic.
    var squared: Set<String> = []
    /// The pentatonic the squares are added to, named in the key.
    var pentatonic: String?
    /// Whether a key under the board says what its marks mean.
    var showsKey = false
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
            marked.isEmpty ? nil : .makesTheMode(notes: modeNotes),
            squared.isEmpty ? nil : .added(to: pentatonic),
            litAre.map(FretboardKey.Mark.lit),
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
        .frame(minHeight: 160, idealHeight: 200)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(summary)
    }

    private func drawNeck(in context: inout GraphicsContext, _ layout: FretboardLayout) {
        let frets = layout.frets
        let neck = CGRect(
            x: layout.x(fretLine: frets.lowerBound), y: layout.y(string: 1),
            width: layout.x(fretLine: frets.upperBound) - layout.x(fretLine: frets.lowerBound),
            height: layout.y(string: 6) - layout.y(string: 1))
        context.fill(Path(neck), with: .color(.secondary.opacity(0.08)))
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

    /// Each string's name at its left end, as tab names them: E A D G B e
    /// from the low string up.
    private func drawStringNames(in context: inout GraphicsContext, _ layout: FretboardLayout) {
        for string in 1...6 {
            context.draw(
                Text(Fretboard.stringName(string)).font(.caption).foregroundStyle(.secondary),
                at: CGPoint(x: layout.stringNameX, y: layout.y(string: string)))
        }
    }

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
        context.fill(Path(roundedRect: bar, cornerRadius: radius), with: .color(.accentColor))
        context.draw(
            Text("\(barre.finger)").font(.system(size: radius * 1.1, weight: .semibold))
                .foregroundStyle(.white),
            at: low)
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
        let color: Color = note.isRoot ? .orange : isMarked ? .purple : .accentColor
        // The note that makes the mode is a diamond, so its shape says it as
        // well as its color.
        let shape =
            isMarked
            ? Self.diamond(around: center, radius: radius * 1.2)
            : squared.contains(place)
                ? Path(roundedRect: dot, cornerRadius: radius * 0.3) : Path(ellipseIn: dot)
        if note.fret == 0 {
            context.stroke(shape, with: .color(color.opacity(faded ? 0.35 : 1)), lineWidth: 2)
        } else {
            context.fill(shape, with: .color(color.opacity(faded ? 0.25 : 1)))
        }
        // Home is ringed, so its shape says it as well as its color.
        if note.isRoot {
            let ring = radius * FretboardLayout.homeRing
            context.stroke(
                Path(
                    ellipseIn: CGRect(
                        x: center.x - ring, y: center.y - ring, width: ring * 2, height: ring * 2)),
                with: .color(color.opacity(faded ? 0.35 : 1)), lineWidth: 1.5)
        }
        if let text = labels["\(note.string)-\(note.fret)"] ?? note.finger.map(String.init), !faded
        {
            context.draw(
                Text(text).font(
                    .system(size: radius * (text.count > 1 ? 0.8 : 1.1), weight: .semibold)
                )
                .foregroundStyle(Self.labelStyle(for: note)),
                at: center)
        }
    }
}

extension FretboardView {
    /// A label's color: an open string's ring is empty, so its label is in
    /// the window's text color; on a filled dot, white, except on orange,
    /// where white is about 2:1 and dark text reads.
    fileprivate static func labelStyle(for note: FretNote) -> Color {
        if note.fret == 0 { return .primary }
        return note.isRoot ? .black : .white
    }
}

#Preview("A minor pentatonic, box 1, the rest faded") {
    let notes = Fretboard.notes(
        of: Scale(key: PitchClass(9), type: .minorPentatonic), in: .number(1))
    return FretboardView(
        notes: notes.inPosition, faded: notes.outside, frets: 0...Fretboard.lastFret,
        summary: "Fretboard: A minor pentatonic, position 1"
    )
    .frame(width: 852)
    .padding()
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

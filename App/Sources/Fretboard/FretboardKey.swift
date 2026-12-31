import SwiftUI
import Theory

/// What a fretboard's marks mean, under the board: only the marks it
/// shows, drawn as the board draws them, so a beginner can read the board
/// without being told.
struct FretboardKey: View {
    /// A mark the board can show.
    enum Mark: Hashable {
        case home, finger
        /// A dashed ring round a finger: the one that lifts a little off
        /// its fret, then goes back down.
        case lifted
        /// A diamond, saying what it marks: the note, or notes, a mode
        /// changes from its home's major or minor, a key's newest sharp
        /// or flat, or the half steps with no note between.
        case diamond(String)
        /// A square, saying what it marks: a note a mode adds to its
        /// pentatonic, "Not in G major pentatonic: added by G Mixolydian".
        case added(String)
        /// The bright dots of a view that picks some notes out, saying
        /// what they are: the chord's notes, to land on.
        case lit(String)
        /// A fret with no dot, saying what it is.
        case blank(String)
        case openString
        /// A board whose notes play when clicked.
        case playable
        /// Faded dots, and faded rings when `withOpenStrings`: one row,
        /// as a ring means an open string whether faded or not.
        case faded(Faded, withOpenStrings: Bool)

        var words: String {
            switch self {
            case .home: "Home note (root)"
            // A home note's "3" read as the 3rd to a student used to
            // diagrams numbered by degree.
            case .finger:
                "Numbers in the dots are fingers, not scale degrees: 1 index, 2 middle, 3 ring, 4 pinky"
            case .lifted:
                "Dashed ring: the finger that lifts a little off its fret, then goes back down"
            case .diamond(let words): words
            case .added(let words): words
            case .lit(let words), .blank(let words): words
            case .playable: "Click any note to hear it"
            case .openString: "Open string, played without fretting"
            case .faded(let faded, let withOpenStrings):
                faded.words + (withOpenStrings ? "; one left of the nut is an open string" : "")
            }
        }
    }

    /// What a board's faded notes are.
    enum Faded {
        /// The scale outside the box or position played.
        case otherPositions
        /// The scale's notes this view doesn't pick out.
        case restOfTheScale

        var words: String {
            switch self {
            case .otherPositions: "Faded: the scale elsewhere on the neck, not played here"
            case .restOfTheScale: "Faded: more of the scale"
            }
        }
    }

    let marks: [Mark]
    @Environment(\.markAccent) private var accent

    var body: some View {
        // One row where it fits, two columns where they do, else one: a
        // single column under a wide board left it a tall list.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { entries }
            twoColumns
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(.callout)
        // A container of the marks' words, a text each, as one element
        // holding the swatches too was read by Apple's audit as a text in
        // a swatch's color, and failed in Light Mode (2026-12-30).
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Key to the neck's marks")
    }

    private var entries: some View {
        ForEach(marks, id: \.self) { entry($0) }
    }

    private var twoColumns: some View {
        let half = (marks.count + 1) / 2
        return Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 4) {
            ForEach(0..<half, id: \.self) { row in
                GridRow {
                    entry(marks[row]).fixedSize()
                    if row + half < marks.count { entry(marks[row + half]).fixedSize() }
                }
            }
        }
    }

    private func entry(_ mark: Mark) -> some View {
        HStack(spacing: 6) {
            // One width for every swatch, so the words line up, each
            // centered in it rather than left with a gap after it.
            symbol(of: mark).frame(width: swatchesWidth)
                .accessibilityHidden(true)
            // Wraps when stacked: the longest row must not set how
            // narrow the screen can be.
            Text(mark.words).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Spelling.spoken(mark.words))
                // In the marks' order, two columns' too, which read across.
                .accessibilitySortPriority(order(of: mark))
        }
    }

    /// Where VoiceOver reads `mark`: the first highest.
    private func order(of mark: Mark) -> Double {
        Double(marks.count - (marks.firstIndex(of: mark) ?? marks.count))
    }

    /// Room for the widest symbol: the faded row's two swatches.
    private var swatchesWidth: CGFloat { 30 }

    @ViewBuilder
    private func symbol(of mark: Mark) -> some View {
        switch mark {
        // Both faded colors, since the board fades its home notes too; a
        // faded open string is drawn as the others are.
        case .faded:
            HStack(spacing: 2) {
                swatch(HomeMark(isFaded: true))
                swatch(FadedDot(color: accent))
            }
        default: swatch(shape(of: mark))
        }
    }

    @ViewBuilder
    private func shape(of mark: Mark) -> some View {
        switch mark {
        case .home: HomeMark(isFaded: false)
        case .finger:
            Circle().fill(accent)
                .overlay { AccentEdge() }
                .overlay {
                    Text("1").font(.system(size: FretboardLayout.smallestLabel, weight: .semibold))
                        .foregroundStyle(DotInkStyle(fill: accent))
                }
        case .lifted:
            // A finger's dot in its dashed ring, as much smaller as the
            // board draws it.
            Circle().strokeBorder(.primary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                .overlay {
                    Circle().fill(accent)
                        .overlay { AccentEdge() }
                        .frame(
                            width: 14 / FretboardLayout.homeRing,
                            height: 14 / FretboardLayout.homeRing)
                }
        case .diamond: Diamond().fill(.purple)
        case .added:
            RoundedRectangle(cornerRadius: 3).fill(accent)
                .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(.primary, lineWidth: 1) }
        case .lit: Circle().fill(accent).overlay { AccentEdge() }
        case .blank: BlankFret()
        case .playable: Image(systemName: "cursorarrow.click").foregroundStyle(.primary)
        case .openString: Circle().strokeBorder(.primary, lineWidth: 2)
        case .faded: FadedDot(color: accent)
        }
    }

    private func swatch(_ shape: some View) -> some View {
        shape.frame(width: 14, height: 14)
    }
}

/// A played dot's edge as the board draws it, in the label color.
private struct AccentEdge: View {
    var body: some View {
        Circle().strokeBorder(.primary, lineWidth: 1)
    }
}

/// Home as the board draws it: an orange dot inside an orange ring, its
/// shape saying it as well as its color; faded, a pale dot outlined.
private struct HomeMark: View {
    let isFaded: Bool

    var body: some View {
        // The ring's line at the swatch's edge, and the dot inside it as
        // much smaller as the board draws it.
        let line: CGFloat = isFaded ? 1 : 1.5
        let dot = (14 - line) / FretboardLayout.homeRing
        ZStack {
            Circle().strokeBorder(FretboardView.home, lineWidth: line)
            Group {
                if isFaded {
                    FadedDot(color: FretboardView.home, outline: AnyShapeStyle(FretboardView.home))
                } else {
                    Circle().fill(FretboardView.home)
                }
            }
            .frame(width: dot, height: dot)
        }
    }
}

/// A faded note as the board draws it: a pale dot of the accent,
/// outlined in the secondary label color, or home's in its orange.
private struct FadedDot: View {
    let color: Color
    var outline = AnyShapeStyle(.secondary)

    var body: some View {
        Circle().fill(color.opacity(FretboardView.fadedFill))
            .overlay { Circle().strokeBorder(outline, lineWidth: 1) }
    }
}

/// A fret with no dot, as the board draws one: a string across a space
/// between two fret wires.
private struct BlankFret: View {
    var body: some View {
        Canvas { context, size in
            var lines = Path()
            lines.move(to: CGPoint(x: 0, y: size.height / 2))
            lines.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            for x in [0.75, size.width - 0.75] {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            context.stroke(lines, with: .color(.secondary), lineWidth: 1.5)
        }
    }
}

/// The diamond the board draws round a marked note.
private struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.closeSubpath()
        }
    }
}

extension FretboardKey.Mark {
    /// Every mark, for the previews.
    fileprivate static let all: [Self] = [
        .home, .finger, .lifted,
        .diamond("F (♭7): the note that turns G major into G Mixolydian"),
        .added("Not in G major pentatonic: added by G Mixolydian"),
        .lit("Bright: the chord's notes, to land on"),
        .blank("Blank fret: a sharp or flat, between two letters"), .openString,
        .faded(.otherPositions, withOpenStrings: true),
        .faded(.restOfTheScale, withOpenStrings: false), .playable,
    ]
}

#Preview("Every mark") {
    FretboardKey(marks: FretboardKey.Mark.all)
        .frame(width: 852, alignment: .leading)
        .padding()
}

#Preview("Every mark, a yellow accent") {
    FretboardKey(marks: FretboardKey.Mark.all)
        .frame(width: 852, alignment: .leading)
        .padding()
        .markAccent(.yellow)
}

#Preview("A chord's marks, two columns") {
    FretboardKey(marks: [
        .home, .lit("Bright: the chord's notes, to land on"),
        .blank("Blank fret: a sharp or flat, between two letters"), .openString,
        .faded(.restOfTheScale, withOpenStrings: false), .playable,
    ])
    .frame(width: 852, alignment: .leading)
    .padding()
}

#Preview("Every mark, narrow") {
    FretboardKey(marks: FretboardKey.Mark.all)
        .frame(width: 380, alignment: .leading)
        .padding()
}

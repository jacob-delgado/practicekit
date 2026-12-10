import SwiftUI
import Theory

/// What a fretboard's marks mean, under the board: only the marks it
/// shows, drawn as the board draws them, so a beginner can read the board
/// without being told.
struct FretboardKey: View {
    /// A mark the board can show.
    enum Mark: Hashable {
        case home, finger
        /// A diamond: the note, or notes, a mode changes from its home's
        /// major or minor.
        case makesTheMode(notes: Int)
        /// A square: a note a mode adds to `pentatonic`, when it is named.
        case added(to: String?)
        /// The bright dots of a view that picks some notes out, saying
        /// what they are: the chord's notes, to land on.
        case lit(String)
        case openString
        /// A board whose notes play when clicked.
        case playable
        /// Faded dots, and faded rings when `withOpenStrings`: one row,
        /// as a ring means an open string whether faded or not.
        case faded(Faded, withOpenStrings: Bool)

        var words: String {
            switch self {
            case .home: "Home note (root)"
            case .finger: "Finger: 1 index, 2 middle, 3 ring, 4 little"
            case .makesTheMode(let notes):
                notes == 1 ? "The note that makes the mode" : "The notes that make the mode"
            case .added(let pentatonic): "Added to \(pentatonic ?? "the pentatonic")"
            case .lit(let words): words
            case .playable: "Click any note to hear it"
            case .openString: "Open string, played without fretting"
            case .faded(let faded, let withOpenStrings):
                faded.words + (withOpenStrings ? "; a ring left of the nut is an open string" : "")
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

    var body: some View {
        // One row where it fits, two columns where they do, else one: a
        // single column under a wide board left it a tall list.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) { entries }
            twoColumns
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Marks: " + marks.map(\.words).joined(separator: "; "))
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
        }
    }

    /// Room for the widest symbol: three swatches when faded rings are
    /// shown, two otherwise.
    private var swatchesWidth: CGFloat {
        marks.contains(.faded(.otherPositions, withOpenStrings: true))
            || marks.contains(.faded(.restOfTheScale, withOpenStrings: true)) ? 46 : 30
    }

    @ViewBuilder
    private func symbol(of mark: Mark) -> some View {
        switch mark {
        // Both faded colors, since the board fades its home notes too,
        // and a faded open string's ring as the board draws it.
        case .faded(_, let withOpenStrings):
            HStack(spacing: 2) {
                swatch(HomeMark(fill: 0.25, ring: 0.35))
                swatch(Circle().fill(Color.accentColor.opacity(0.25)))
                if withOpenStrings {
                    swatch(Circle().strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 2))
                }
            }
        default: swatch(shape(of: mark))
        }
    }

    @ViewBuilder
    private func shape(of mark: Mark) -> some View {
        switch mark {
        case .home: HomeMark(fill: 1, ring: 1)
        case .finger:
            Circle().fill(Color.accentColor)
                .overlay {
                    Text("1").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                }
        case .makesTheMode: Diamond().fill(.purple)
        case .added: RoundedRectangle(cornerRadius: 3).fill(Color.accentColor)
        case .lit: Circle().fill(Color.accentColor)
        case .playable: Image(systemName: "cursorarrow.click").foregroundStyle(.primary)
        case .openString: Circle().strokeBorder(Color.accentColor, lineWidth: 2)
        case .faded: Circle().fill(Color.accentColor.opacity(0.25))
        }
    }

    private func swatch(_ shape: some View) -> some View {
        shape.frame(width: 14, height: 14)
    }
}

/// Home as the board draws it: an orange dot inside an orange ring, its
/// shape saying it as well as its color; `fill` and `ring` are their
/// opacities, lower for a faded note.
private struct HomeMark: View {
    let fill: Double
    let ring: Double

    var body: some View {
        // The ring's line at the swatch's edge, and the dot inside it as
        // much smaller as the board draws it.
        let dot = (14 - 1.5) / FretboardLayout.homeRing
        ZStack {
            Circle().strokeBorder(Color.orange.opacity(ring), lineWidth: 1.5)
            Circle().fill(Color.orange.opacity(fill)).frame(width: dot, height: dot)
        }
    }
}

/// The diamond of the note that makes the mode, as the board draws it.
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
        .home, .finger, .makesTheMode(notes: 1), .added(to: "G major pentatonic"),
        .lit("Bright: the chord's notes, to land on"), .openString,
        .faded(.otherPositions, withOpenStrings: true),
        .faded(.restOfTheScale, withOpenStrings: false), .playable,
    ]
}

#Preview("Every mark") {
    FretboardKey(marks: FretboardKey.Mark.all)
        .frame(width: 852, alignment: .leading)
        .padding()
}

#Preview("Every mark, narrow") {
    FretboardKey(marks: FretboardKey.Mark.all)
        .frame(width: 380, alignment: .leading)
        .padding()
}

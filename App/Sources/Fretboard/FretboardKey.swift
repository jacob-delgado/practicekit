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
        case openString
        case faded(Faded)
        /// A faded ring: one of the faded notes on an open string.
        case fadedOpenString(Faded)

        var words: String {
            switch self {
            case .home: "Home note (root)"
            case .finger: "Finger: 1 index, 2 middle, 3 ring, 4 pinky"
            case .makesTheMode(let notes):
                notes == 1 ? "The note that makes the mode" : "The notes that make the mode"
            case .added(let pentatonic): "Added to \(pentatonic ?? "the pentatonic")"
            case .openString: "Open string, played without fretting"
            case .faded(.otherPositions): "Faded: the scale in other positions, not played here"
            case .faded(.restOfTheScale): "Faded: more of the scale"
            case .fadedOpenString(.otherPositions):
                "Faded ring: an open string in another position, not played here"
            case .fadedOpenString(.restOfTheScale): "Faded ring: more of the scale, an open string"
            }
        }
    }

    /// What a board's faded notes are.
    enum Faded {
        /// The scale outside the position played.
        case otherPositions
        /// The scale's notes this view doesn't pick out.
        case restOfTheScale
    }

    let marks: [Mark]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Marks: " + marks.map(\.words).joined(separator: "; "))
    }

    private var entries: some View {
        ForEach(marks, id: \.self) { mark in
            HStack(spacing: 6) {
                // One width for every swatch, so the words line up.
                symbol(of: mark).frame(width: 30, alignment: .leading)
                    .accessibilityHidden(true)
                Text(mark.words).fixedSize()
            }
        }
    }

    @ViewBuilder
    private func symbol(of mark: Mark) -> some View {
        switch mark {
        // Both faded colors, since the board fades its home notes too.
        case .faded:
            HStack(spacing: 2) {
                swatch(HomeMark(fill: 0.25, ring: 0.35))
                swatch(Circle().fill(Color.accentColor.opacity(0.25)))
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
        case .openString: Circle().strokeBorder(Color.accentColor, lineWidth: 2)
        // As faded as the board draws a faded open string's ring.
        case .fadedOpenString: Circle().strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 2)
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
        .home, .finger, .makesTheMode(notes: 1), .added(to: "G major pentatonic"), .openString,
        .faded(.otherPositions), .fadedOpenString(.otherPositions), .faded(.restOfTheScale),
        .fadedOpenString(.restOfTheScale),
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

import Practice
import SwiftUI
import Theory

/// A guitar neck seen from the player: high E at the top, frets left to
/// right, with a dot for each fretted note and the finger number inside it.
/// Used by the warm-up now and the scale step next.
struct FretboardView: View {
    let notes: [FretNote]
    /// More of the scale, drawn faded for reference.
    var faded: [FretNote] = []
    /// The frets drawn; the first is the fret line left of the first space.
    var frets: ClosedRange<Int> = 3...9
    /// What VoiceOver reads for the whole board.
    let summary: String
    /// Text drawn in a note instead of its finger ("G", "5"), by
    /// "string-fret".
    var labels: [String: String] = [:]
    /// Notes drawn as a diamond, by "string-fret": a mode's color note.
    var marked: Set<String> = []
    /// Notes drawn as a square, by "string-fret": what a mode adds to a
    /// pentatonic box.
    var squared: Set<String> = []
    /// Called with the note under a click, to play it.
    var play: ((FretNote) -> Void)?

    private static let markers: Set<Int> = [3, 5, 7, 9, 15, 17, 19, 21]
    /// The octaves, marked with two dots as a guitar's neck is.
    private static let octaveMarkers: Set<Int> = [12, 24]

    var body: some View {
        Canvas { context, size in
            let layout = Layout(size: size, frets: frets)
            drawNeck(in: &context, layout)
            for note in faded where frets.contains(note.fret) {
                drawNote(note, in: &context, layout, faded: true)
            }
            for note in notes where frets.contains(note.fret) {
                drawNote(note, in: &context, layout, faded: false)
            }
        }
        .overlay {
            if play != nil {
                GeometryReader { geometry in
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            if let note = note(at: location, size: geometry.size) { play?(note) }
                        }
                }
            }
        }
        .frame(minHeight: 160, idealHeight: 200)
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(summary)
    }

    /// The drawn note nearest `point`, if the click is close to one.
    private func note(at point: CGPoint, size: CGSize) -> FretNote? {
        let layout = Layout(size: size, frets: frets)
        let candidates = (notes + faded).filter { frets.contains($0.fret) }
        func center(_ note: FretNote) -> CGPoint {
            let x =
                note.fret == 0
                ? layout.x(fretLine: frets.lowerBound) - 10 : layout.x(space: note.fret)
            return CGPoint(x: x, y: layout.y(string: note.string))
        }
        let nearest = candidates.min {
            hypot(center($0).x - point.x, center($0).y - point.y)
                < hypot(center($1).x - point.x, center($1).y - point.y)
        }
        guard let nearest,
            hypot(center(nearest).x - point.x, center(nearest).y - point.y)
                < min(layout.fretWidth, layout.stringGap) * 0.6
        else { return nil }
        return nearest
    }

    private struct Layout {
        let size: CGSize
        let frets: ClosedRange<Int>
        var inset: CGFloat { 24 }
        /// Room under the neck for the fret numbers, clear of the dots.
        var bottom: CGFloat { 44 }
        /// Room left of the first fret line: on a board from the nut, the
        /// widest open string's ring (a dot's radius is at most 0.36 of a
        /// string gap) and its gap to the nut.
        var leading: CGFloat {
            frets.lowerBound == 0 ? max(inset, stringGap * 0.72 + 8) : inset
        }
        var spaces: Int { frets.count - 1 }
        var fretWidth: CGFloat { (size.width - leading - inset) / CGFloat(max(spaces, 1)) }
        var stringGap: CGFloat { (size.height - inset - bottom) / 5 }

        func x(fretLine fret: Int) -> CGFloat {
            leading + CGFloat(fret - frets.lowerBound) * fretWidth
        }

        /// The middle of the space behind `fret`, where a finger goes.
        func x(space fret: Int) -> CGFloat { x(fretLine: fret) - fretWidth / 2 }

        func y(string: Int) -> CGFloat { inset + CGFloat(string - 1) * stringGap }
    }

    private func drawNeck(in context: inout GraphicsContext, _ layout: Layout) {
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
                for height in Self.markerHeights(at: fret, layout) {
                    let dot = CGRect(
                        x: layout.x(space: fret) - 4, y: height - 4, width: 8, height: 8)
                    context.fill(Path(ellipseIn: dot), with: .color(.secondary.opacity(0.4)))
                }
            }
            if fret > frets.lowerBound {
                context.draw(
                    Text("\(fret)").font(.caption).foregroundStyle(.secondary),
                    at: CGPoint(x: layout.x(space: fret), y: neck.maxY + layout.bottom * 0.7))
            }
        }
        for string in 1...6 {
            var line = Path()
            line.move(to: CGPoint(x: neck.minX, y: layout.y(string: string)))
            line.addLine(to: CGPoint(x: neck.maxX, y: layout.y(string: string)))
            context.stroke(
                line, with: .color(.primary.opacity(0.6)), lineWidth: 0.8 + CGFloat(string) * 0.25)
        }
    }

    /// Where the inlay dots of `fret` sit across the neck: one in the
    /// middle, two at an octave (between the B and G strings and between
    /// the D and A), none on other frets.
    private static func markerHeights(at fret: Int, _ layout: Layout) -> [CGFloat] {
        if octaveMarkers.contains(fret) {
            return [
                (layout.y(string: 2) + layout.y(string: 3)) / 2,
                (layout.y(string: 4) + layout.y(string: 5)) / 2,
            ]
        }
        return markers.contains(fret) ? [(layout.y(string: 1) + layout.y(string: 6)) / 2] : []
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
        _ note: FretNote, in context: inout GraphicsContext, _ layout: Layout, faded: Bool
    ) {
        let radius = min(layout.stringGap, layout.fretWidth) * (faded ? 0.24 : 0.36)
        // An open string sits just left of the nut line.
        let x =
            note.fret == 0
            ? layout.x(fretLine: frets.lowerBound) - radius - 4 : layout.x(space: note.fret)
        let center = CGPoint(x: x, y: layout.y(string: note.string))
        let dot = CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let place = "\(note.string)-\(note.fret)"
        let isMarked = marked.contains(place)
        let color: Color = note.isRoot ? .orange : isMarked ? .purple : .accentColor
        // The color note is a diamond, so its shape says it as well as its color.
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

#Preview("G Mixolydian, the color note a diamond") {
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

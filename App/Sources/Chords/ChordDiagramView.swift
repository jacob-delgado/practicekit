import SwiftUI
import Theory

/// A chord box as chord books draw it: the six strings top to bottom from
/// the low E on the left, named under it as every neck names them (E A D
/// G B e), five frets down, an x over a string not played and an o over
/// an open one, finger numbers in the dots, and a barre as one bar across
/// its strings. The nut is a heavy line; up the neck the starting fret is
/// written beside the first row ("8fr"); behind a capo the capo takes the
/// nut's place, labeled with its fret.
struct ChordDiagramView: View {
    let voicing: Voicing

    var body: some View {
        Canvas { context, size in
            let box = Box(size: size, firstFret: Self.firstFret(of: voicing))
            drawGrid(in: context, box)
            drawOpenAndMuted(in: context, box)
            drawPresses(in: context, box)
            drawStringNames(in: context, box)
        }
        // Big enough for a finger number of about 9 points in its dot.
        .frame(width: 136, height: 158)
        .accessibilityHidden(true)
    }

    /// The fret the box starts at: 1 unless the shape reaches past fret 5.
    private static func firstFret(of voicing: Voicing) -> Int {
        let fretted = voicing.frets.compactMap { $0 }.filter { $0 > 0 }
        return (fretted.max() ?? 0) > 5 ? (fretted.min() ?? 1) : 1
    }

    private func drawGrid(in context: GraphicsContext, _ box: Box) {
        for string in 0..<6 {
            var line = Path()
            line.move(to: CGPoint(x: box.x(string), y: box.top))
            line.addLine(to: CGPoint(x: box.x(string), y: box.bottom))
            context.stroke(line, with: .color(.secondary), lineWidth: 1)
        }
        for fret in 0...5 {
            var line = Path()
            let y = box.top + CGFloat(fret) * box.row
            line.move(to: CGPoint(x: box.x(0), y: y))
            line.addLine(to: CGPoint(x: box.x(5), y: y))
            context.stroke(line, with: .color(.secondary), lineWidth: 1)
        }
        if voicing.capo > 0 {
            // Over the top fret's line, ending a point above the first
            // row's dots, which it overlapped when centered on the line.
            let bottom = box.top + box.row / 2 - box.radius - 1
            let bar = CGRect(
                x: box.x(0) - 6, y: bottom - 12, width: box.x(5) - box.x(0) + 12, height: 12)
            // Opaque, as a capo is: a see-through bar let the strings and
            // the top fret's line run through its label. Against the window
            // it measures only 1.37:1 in light and 1.77:1 in dark, so the
            // label carries what it is, never the color alone.
            context.fill(
                Path(roundedRect: bar, cornerRadius: 6),
                with: .color(Color(nsColor: .unemphasizedSelectedContentBackgroundColor)))
            context.draw(
                Text("Capo \(voicing.capo)").font(.caption2.bold()),
                at: CGPoint(x: bar.midX, y: bar.midY))
        } else if box.firstFret == 1 {
            var nut = Path()
            nut.move(to: CGPoint(x: box.x(0) - 0.5, y: box.top))
            nut.addLine(to: CGPoint(x: box.x(5) + 0.5, y: box.top))
            context.stroke(nut, with: .color(.primary), lineWidth: 4)
        } else {
            context.draw(
                Text("\(box.firstFret)fr").font(.caption2),
                at: CGPoint(x: box.x(0) - box.radius - 6, y: box.top + box.row / 2),
                anchor: .trailing)
        }
    }

    /// Each string's name under it, low E first: E A D G B e, in the label
    /// color, as a beginner tells e from E by it.
    private func drawStringNames(in context: GraphicsContext, _ box: Box) {
        for string in 0..<6 {
            context.draw(
                Text(Fretboard.stringName(6 - string)).font(.caption2).foregroundStyle(.primary),
                at: CGPoint(x: box.x(string), y: box.bottom + 10))
        }
    }

    private func drawOpenAndMuted(in context: GraphicsContext, _ box: Box) {
        let y = box.top - (voicing.capo > 0 ? 15 : 9)
        for (string, fret) in voicing.frets.enumerated() where (fret ?? 0) == 0 {
            context.draw(
                Text(fret == nil ? "×" : "○").font(.caption2),
                at: CGPoint(x: box.x(string), y: y))
        }
    }

    /// A dot for each finger, and a bar for a finger laid across strings,
    /// each edged in the label color, as the neck edges its barres: the
    /// accent is the person's, and a yellow dot all but vanished on the
    /// window, leaving its finger's number with no mark round it.
    private func drawPresses(in context: GraphicsContext, _ box: Box) {
        let barres = voicing.barres
        for barre in barres {
            let y = box.y(barre.fret)
            let left = box.x(barre.strings.lowerBound) - box.radius
            let width = box.x(barre.strings.upperBound) + box.radius - left
            let bar = CGRect(x: left, y: y - box.radius, width: width, height: box.radius * 2)
            drawPress(Path(roundedRect: bar, cornerRadius: box.radius), in: context)
            drawFinger(
                barre.finger, at: CGPoint(x: box.x(barre.strings.lowerBound), y: y), in: context,
                box)
        }
        for (string, fret) in voicing.frets.enumerated() {
            guard let fret, fret > 0,
                !barres.contains(where: { $0.fret == fret && $0.strings.contains(string) })
            else { continue }
            let center = CGPoint(x: box.x(string), y: box.y(fret))
            drawPress(
                Path(
                    ellipseIn: CGRect(
                        x: center.x - box.radius, y: center.y - box.radius,
                        width: box.radius * 2, height: box.radius * 2)),
                in: context)
            if let finger = voicing.fingers[string] {
                drawFinger(finger, at: center, in: context, box)
            }
        }
    }

    /// A dot or barre: the accent, edged in the label color.
    private func drawPress(_ shape: Path, in context: GraphicsContext) {
        context.fill(shape, with: .color(context.environment.markAccent))
        context.edgeInLabelColor(shape)
    }

    private func drawFinger(
        _ finger: Int, at center: CGPoint, in context: GraphicsContext, _ box: Box
    ) {
        context.draw(
            Text("\(finger)").font(.system(size: box.radius * 1.3, weight: .semibold))
                .foregroundStyle(
                    FretboardView.ink(
                        on: context.environment.markAccent, in: context.environment)),
            at: center)
    }

    /// Where the strings and frets fall in a box of a given size.
    private struct Box {
        let size: CGSize
        let firstFret: Int
        /// Room on the left for "10fr" clear of a dot on the low E, above
        /// for a capo and the o and x, and below for the strings' names.
        private let left: CGFloat = 40
        let top: CGFloat = 26
        private let below: CGFloat = 20

        var gap: CGFloat { (size.width - left - 8) / 5 }
        var row: CGFloat { (size.height - top - below) / 5 }
        var bottom: CGFloat { top + row * 5 }
        var radius: CGFloat { min(gap, row) * 0.38 }

        func x(_ string: Int) -> CGFloat { left + CGFloat(string) * gap }
        func y(_ fret: Int) -> CGFloat { top + (CGFloat(fret - firstFret) + 0.5) * row }
    }
}

#Preview("G, every way to play it") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(7), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
}

#Preview("F, a yellow accent") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(5), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
    .markAccent(.yellow)
}

#Preview("F, a graphite accent") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(5), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
    .markAccent(.gray)
}

#Preview("F, with a capo shape") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(5), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
}

#Preview("D, up the neck") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(2), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
}

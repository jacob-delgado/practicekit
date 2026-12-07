import SwiftUI
import Theory

/// A chord box: the six strings top to bottom from the low E on the left,
/// five frets down, an x over a string not played and an o over an open
/// one, finger numbers in the dots, and the starting fret when it is not
/// the first.
struct ChordDiagramView: View {
    let voicing: Voicing

    private var firstFret: Int {
        let fretted = voicing.frets.compactMap { $0 }.filter { $0 > 0 }
        return (fretted.max() ?? 0) > 5 ? (fretted.min() ?? 1) : 1
    }

    var body: some View {
        Canvas { context, size in
            let left: CGFloat = 18
            let top: CGFloat = 18
            let gap = (size.width - left - 10) / 5
            let row = (size.height - top - 6) / 5
            for string in 0..<6 {
                var line = Path()
                let x = left + CGFloat(string) * gap
                line.move(to: CGPoint(x: x, y: top))
                line.addLine(to: CGPoint(x: x, y: top + row * 5))
                context.stroke(line, with: .color(.secondary), lineWidth: 1)
            }
            for fret in 0...5 {
                var line = Path()
                let y = top + CGFloat(fret) * row
                line.move(to: CGPoint(x: left, y: y))
                line.addLine(to: CGPoint(x: left + gap * 5, y: y))
                context.stroke(
                    line, with: .color(.secondary), lineWidth: fret == 0 && firstFret == 1 ? 3 : 1)
            }
            if firstFret > 1 {
                context.draw(
                    Text("\(firstFret)").font(.caption2).foregroundStyle(.secondary),
                    at: CGPoint(x: 6, y: top + row / 2))
            }
            for (string, fret) in voicing.frets.enumerated() {
                let x = left + CGFloat(string) * gap
                guard let fret, fret > 0 else {
                    context.draw(
                        Text(fret == nil ? "×" : "○").font(.caption2).foregroundStyle(.secondary),
                        at: CGPoint(x: x, y: top - 8))
                    continue
                }
                let y = top + (CGFloat(fret - firstFret) + 0.5) * row
                let radius = min(gap, row) * 0.38
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                    with: .color(.accentColor))
                if let finger = voicing.fingers[string] {
                    context.draw(
                        Text("\(finger)").font(.system(size: radius * 1.2, weight: .semibold))
                            .foregroundStyle(.white),
                        at: CGPoint(x: x, y: y))
                }
            }
        }
        .frame(width: 96, height: 112)
        .accessibilityHidden(true)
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

#Preview("D, up the neck") {
    HStack(alignment: .top, spacing: 12) {
        ForEach(ChordShapes.ways(toPlay: Chord(root: PitchClass(2), quality: .major))) { way in
            ChordDiagramView(voicing: way)
        }
    }
    .padding()
}

import SwiftUI
import Theory

/// Under the song's chords, its chords outside the key: what they are,
/// then a line for each saying what it does and what to play while it
/// sounds, with why it fits a click (or a key) away. Past three, the rest
/// fold away, so the shapes stay in view.
struct OutsideChordLines: View {
    /// "C and E7 aren't in D major. Songs do this often: play them as
    /// written."
    let lead: OutsideChordsLead
    let lines: [OutsideChordLine]
    @State private var showsAll = false
    @State private var explained: OutsideChordLine.ID?

    private static let shownFolded = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lead.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(lead.spoken)
            ForEach(shown) { line in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(line.sentence)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(line.spoken)
                    whyButton(line)
                }
            }
            if lines.count > Self.shownFolded {
                Button(showsAll ? "Show Fewer" : "Show \(lines.count - Self.shownFolded) More") {
                    showsAll.toggle()
                }
            }
        }
    }

    private var shown: ArraySlice<OutsideChordLine> {
        showsAll ? lines[...] : lines.prefix(Self.shownFolded)
    }

    /// Opens why `line`'s chord fits, which a novice needs once and a
    /// player knows, so it waits behind a button the keyboard reaches.
    private func whyButton(_ line: OutsideChordLine) -> some View {
        Button {
            explained = line.id
        } label: {
            // Primary, as the system's gray fails the contrast audit at
            // body size (App/CLAUDE.md).
            Image(systemName: "info.circle").foregroundStyle(.primary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Why \(line.spokenName) fits")
        .help("Why \(line.name) fits")
        .popover(
            isPresented: Binding(
                get: { explained == line.id }, set: { if !$0 { explained = nil } }),
            arrowEdge: .trailing
        ) {
            Text(line.explanation)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 320, alignment: .leading)
                .padding()
                .accessibilityLabel(line.spokenExplanation)
        }
    }
}

#Preview("Four chords outside D major, folded") {
    let key = ModalScale(home: PitchClass(2), mode: .ionian)
    let progression = ["D", "C", "G", "E7", "A", "Bb", "F", "Ebdim", "Em"].compactMap(
        Chord.init(symbol:))
    let lines = key.outsideChords(of: progression).map { outside in
        OutsideChordLine(
            name: outside.name, sentence: outside.sentence(in: nil),
            spoken: outside.spokenSentence(in: nil), explanation: outside.explanation,
            spokenExplanation: outside.spokenExplanation, spokenName: outside.name,
            isRare: outside.role == .outside)
    }
    OutsideChordLines(
        lead: OutsideChordsLead(
            text:
                "C, E7, B♭, F and D♯dim aren't in D major. Songs do this often: play them as written.",
            spoken:
                "C major, E seven, B flat major, F major and D sharp diminished aren't in D major. Songs do this often: play them as written."
        ),
        lines: lines
    )
    .padding()
    .frame(width: 640)
}

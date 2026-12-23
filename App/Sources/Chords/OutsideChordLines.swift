import SwiftUI
import Theory

/// Under the song's chords, its chords outside the key: what they are,
/// then a line for each saying what it does and what to play while it
/// sounds, with why it fits a click (or a key) away, opening under the
/// line. Past three, the rest fold away, so the shapes stay in view.
struct OutsideChordLines: View {
    /// "C and E7 aren't in D major. Songs do this often: play them as
    /// written."
    let lead: OutsideChordsLead
    let lines: [OutsideChordLine]
    @State private var showsAll = false
    @State private var explained: OutsideChordLine.ID?

    private static let shownFolded = 3

    /// The lines, with why `explaining`'s chord fits already shown, as
    /// after a click on its button.
    init(
        lead: OutsideChordsLead, lines: [OutsideChordLine],
        explaining: OutsideChordLine.ID? = nil
    ) {
        self.lead = lead
        self.lines = lines
        _explained = State(initialValue: explaining)
    }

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
                if explained == line.id {
                    Text(line.explanation)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 16)
                        .accessibilityLabel(line.spokenExplanation)
                }
            }
            if lines.count > Self.shownFolded {
                Button(showsAll ? "Show Fewer" : "Show \(lines.count - Self.shownFolded) More") {
                    showsAll.toggle()
                }
            }
        }
        // A reason closes with its line, so a key that takes the chord in
        // and back out doesn't bring it back open.
        .onChange(of: lines.map(\.id)) { _, shownNow in
            if let explained, !shownNow.contains(explained) { self.explained = nil }
        }
    }

    private var shown: ArraySlice<OutsideChordLine> {
        showsAll ? lines[...] : lines.prefix(Self.shownFolded)
    }

    /// Shows why `line`'s chord fits, under it, and hides it again: a
    /// novice needs it once and a player knows it, so it waits behind a
    /// button the keyboard reaches. Inline, as it was built when a popover
    /// failed the audit for having no description: SwiftUI leaves a
    /// popover's own window unnamed, and a label on what it held didn't
    /// name it. A popover presented with `popover(named:...)` passes, as the
    /// person menu's, Add Chords…'s and the song status's do.
    private func whyButton(_ line: OutsideChordLine) -> some View {
        let isShown = explained == line.id
        return Button {
            explained = isShown ? nil : line.id
        } label: {
            // Primary, as the system's gray fails the contrast audit at
            // body size (App/CLAUDE.md).
            Image(systemName: isShown ? "info.circle.fill" : "info.circle")
                .foregroundStyle(.primary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Why \(line.spokenName) fits")
        // The Mac's words for a disclosure: "Hidden" sounded as if the
        // button were.
        .accessibilityValue(isShown ? "Expanded" : "Collapsed")
        .help(isShown ? "Hide why \(line.name) fits" : "Why \(line.name) fits")
    }
}

#Preview("Four chords outside D major, folded") {
    OutsideChordLines(lead: PreviewOutsideChords.lead, lines: PreviewOutsideChords.lines)
        .padding()
        .frame(width: 640)
}

#Preview("Why C fits, shown") {
    OutsideChordLines(
        lead: PreviewOutsideChords.lead, lines: PreviewOutsideChords.lines,
        explaining: PreviewOutsideChords.lines.first?.id
    )
    .padding()
    .frame(width: 640)
}

/// A D major song's chords outside its key, for the previews.
private enum PreviewOutsideChords {
    static let lines: [OutsideChordLine] = {
        let key = ModalScale(home: PitchClass(2), mode: .ionian)
        let progression = ["D", "C", "G", "E7", "A", "Bb", "F", "Ebdim", "Em"].compactMap(
            Chord.init(symbol:))
        return key.outsideChords(of: progression).map { outside in
            OutsideChordLine(
                name: outside.name, sentence: outside.sentence(in: nil),
                spoken: outside.spokenSentence(in: nil), explanation: outside.explanation,
                spokenExplanation: outside.spokenExplanation, spokenName: outside.name,
                isRare: outside.role == .outside)
        }
    }()

    static let lead = OutsideChordsLead(
        text:
            "C, E7, B♭, F and D♯dim aren't in D major. Songs do this often: play them as written.",
        spoken:
            "C major, E seven, B flat major, F major and D sharp diminished aren't in D major. Songs do this often: play them as written."
    )
}

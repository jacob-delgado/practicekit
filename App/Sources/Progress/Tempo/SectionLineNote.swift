import Practice
import SwiftUI

/// Under a section's tempo chart: that the line is the section played on
/// its own, and that whether the song is ready goes by runs of the whole
/// song (docs/design.md, *Progress*), with a button to chart the whole
/// song when it has a line. A clean chorus is not a clean song, and a
/// section's line near the dashed full speed can read as nearly there.
/// Once the section holds full speed, the next step: play it in context,
/// out through the section it lies in, where it lies in one.
struct SectionLineNote: View {
    /// The section's name, as the chooser lists it.
    let section: String
    let song: String
    /// The name of the section of the person's own it lies in, if any.
    var around: String?
    /// Whether the whole song has a line of its own to show.
    let songHasALine: Bool
    /// Whether the section held the song's full speed on its latest day.
    var holdsFullSpeed = false
    let showWholeSong: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if holdsFullSpeed {
                TintedIconLabel.success("\(section) holds full speed on its own.")
                Text(inContext).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Text(sentence).fixedSize(horizontal: false, vertical: true)
                if songHasALine {
                    Button("Show Whole Song", action: showWholeSong)
                        .help("Chart \(song) played start to finish")
                }
            }
        }
    }

    /// The way back out to the whole song: "…into the bar after, then in
    /// Chorus, then in the whole song."
    private var inContext: String {
        let through = around.map { "then in \($0), " } ?? ""
        return
            "Next, play it in context: from the bar before it into the bar after, \(through)then in the whole song."
    }

    private var sentence: String {
        let rule =
            "\(section) played on its own. Whether you can play \(song) goes by runs of the whole song"
        return songHasALine
            ? "\(rule)."
            : "\(rule), which isn't \(PracticeRules().cleanToPass) clean in a row yet."
    }
}

#Preview("A section of a song with a line") {
    SectionLineNote(section: "Chorus", song: "Morning Light", songHasALine: true) {}
        .frame(width: 812)
        .padding()
}

#Preview("A section at full speed") {
    SectionLineNote(
        section: "Chorus", song: "Morning Light", songHasALine: true, holdsFullSpeed: true
    ) {}
    .frame(width: 812)
    .padding()
}

#Preview("A part marked inside another at full speed") {
    SectionLineNote(
        section: "Hard bar", song: "Morning Light", around: "Chorus", songHasALine: true,
        holdsFullSpeed: true
    ) {}
    .frame(width: 812)
    .padding()
}

#Preview("A section of a song without one") {
    SectionLineNote(section: "Guitar Solo", song: "Harbor Road", songHasALine: false) {}
        .frame(width: 812)
        .padding()
}

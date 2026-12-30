import Practice
import SwiftUI

/// Under a section's tempo chart: that the line is the section played on
/// its own, and that whether the song is ready goes by runs of the whole
/// song (docs/design.md, *Progress*), with a button to chart the whole
/// song when it has a line. A clean chorus is not a clean song, and a
/// section's line near the dashed full speed can read as nearly there.
/// Once the section holds full speed, the next step: play it in context,
/// back out through each section it lies in, as the coach says it.
struct SectionLineNote: View {
    /// The section's name, as the chooser lists it.
    let section: String
    let song: String
    /// The way back out through the sections it lies in, if any: "all of
    /// Chorus" (``SongSections/wayOut(from:before:)``).
    var wayOut: String?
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

    /// The way back out to the whole song, as the coach says it: "…into
    /// the bar after, then all of Chorus, then the whole song."
    private var inContext: String {
        let through = wayOut.map { "then \($0), " } ?? ""
        return
            "Next, play it in context: from the bar before it into the bar after, \(through)then the whole song."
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
        section: "Hard bar", song: "Morning Light", wayOut: "all of Chorus", songHasALine: true,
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

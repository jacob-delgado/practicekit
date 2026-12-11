import SwiftUI

/// Under a section's tempo chart: that the line is the section played on
/// its own, and that whether the song is ready goes by runs of the whole
/// song (docs/design.md, *Progress*), with a button to chart the whole
/// song when it has a line. A clean chorus is not a clean song, and a
/// section's line near the dashed full speed can read as nearly there.
struct SectionLineNote: View {
    /// The section's name, as the chooser lists it.
    let section: String
    let song: String
    /// Whether the whole song has a line of its own to show.
    let songHasALine: Bool
    let showWholeSong: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(sentence).fixedSize(horizontal: false, vertical: true)
            if songHasALine {
                Button("Show Whole Song", action: showWholeSong)
                    .help("Chart \(song) played start to finish")
            }
        }
    }

    private var sentence: String {
        let rule =
            "\(section) played on its own. Whether you can play \(song) goes by runs of the whole song"
        return songHasALine
            ? "\(rule)."
            : "\(rule), which isn't \(AppSettings.rules.cleanToPass) clean in a row yet."
    }
}

#Preview("A section of a song with a line") {
    SectionLineNote(section: "Chorus", song: "Morning Light", songHasALine: true) {}
        .frame(width: 812)
        .padding()
}

#Preview("A section of a song without one") {
    SectionLineNote(section: "Guitar Solo", song: "Harbor Road", songHasALine: false) {}
        .frame(width: 812)
        .padding()
}

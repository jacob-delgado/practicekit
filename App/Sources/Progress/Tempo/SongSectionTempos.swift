import Journal
import Practice
import PracticeVocabulary
import SwiftUI

/// Under a whole song's tempo chart (docs/design.md, *Progress*): why its
/// line stayed still when a section was played since, and its sections
/// with a line, each at its latest tempo, each charting its own. Before
/// it, the only way to a section's line was the chooser, which a novice
/// never found, and a teacher couldn't see which section held the song
/// back.
struct SongSectionTempos: View {
    /// A section of the song, as the chooser names it, at its latest tempo.
    struct Row: Identifiable {
        let line: TempoLine
        let name: String
        let bpm: Int
        var id: TempoLine { line }
    }

    let song: String
    let sections: [Row]
    /// The name of the section played since the song's line last moved.
    let laterHeldSectionName: String?
    let chart: (TempoLine) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let laterHeldSectionName {
                // After a great chorus, a still line read as the app
                // losing it.
                Text(
                    "Your latest runs in a row were of \(laterHeldSectionName) on its own: \(song)'s line moves when you play it start to finish."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            if !sections.isEmpty {
                // What the buttons do and what their tempos are: "its
                // latest tempo" left both unsaid.
                Text(
                    "Chart a section on its own; each shows the tempo it last held \(PracticeRules().cleanToPass) clean in a row:"
                )
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)],
                    alignment: .leading, spacing: 6
                ) {
                    ForEach(sections) { section in
                        Button("\(section.name), \(section.bpm) BPM") { chart(section.line) }
                            .help("Chart \(section.name) on its own")
                            // Its verb first, as a button's name is.
                            .accessibilityLabel(
                                "Chart \(section.name), held at \(section.bpm) BPM")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sections of \(song)")
            }
        }
    }
}

#Preview("Sections, one played since") {
    let harborRoad = SongID()
    return SongSectionTempos(
        song: "Harbor Road",
        sections: [
            .init(line: TempoLine(song: harborRoad, sectionID: .verse), name: "Verse", bpm: 68),
            .init(line: TempoLine(song: harborRoad, sectionID: .chorus), name: "Chorus", bpm: 72),
            .init(
                line: TempoLine(song: harborRoad, sectionID: .solo), name: "Guitar Solo", bpm: 58),
        ],
        laterHeldSectionName: "Chorus"
    ) { _ in }
    .frame(width: 812, alignment: .leading)
    .padding()
}

#Preview("Many sections, two sharing a name") {
    let names = ["Intro", "Verse", "Chorus (1:12)", "Verse 2", "Chorus (2:30)", "Bridge", "Outro"]
    let morningLight = SongID()
    return SongSectionTempos(
        song: "Morning Light",
        sections: names.enumerated().map { index, name in
            .init(
                line: TempoLine(song: morningLight, sectionID: SectionID()), name: name,
                bpm: 60 + index * 2)
        },
        laterHeldSectionName: nil
    ) { _ in }
    .frame(width: 812, alignment: .leading)
    .padding()
}

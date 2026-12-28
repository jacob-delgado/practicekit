import PracticeVocabulary
import Reports
import SwiftUI

/// A reviewer's suggested goals: those added, each with a way to take it
/// back (its Remove button, the Delete key once it is clicked, or its
/// shortcut menu), and a button that opens the fields for another. A
/// field on the page would take the keyboard as the window opens, so the
/// fields come when asked for.
struct SuggestedGoalsSection: View {
    @Binding var goals: [PracticeReport.SuggestedGoal]
    /// The songs a tempo or streak can be for: those the report practiced.
    let songs: [GoalSong]
    /// The clean runs in a row a tempo is held for.
    let cleanInARow: Int
    @State private var isAdding = false

    var body: some View {
        Section("Suggested goals") {
            ForEach(goals) { goal in
                row(goal)
            }
            Button("Suggest a Goal…") { isAdding = true }
                .popover(named: "A suggested goal", isPresented: $isAdding, arrowEdge: .bottom) {
                    SuggestedGoalEntry(songs: songs, cleanInARow: cleanInARow) { goal in
                        goals.append(goal)
                        isAdding = false
                    }
                }
        }
    }

    private func row(_ goal: PracticeReport.SuggestedGoal) -> some View {
        HStack {
            Text("By \(goal.day.formatted(date: .abbreviated, time: .omitted)): \(goal.text)")
            Spacer()
            Button("Remove", systemImage: "minus.circle") { remove(goal) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(goal.text)")
                .help("Remove this goal")
        }
        // Clicked, the row takes the keys, so Delete removes it, as a
        // Mac list's selected row.
        .focusable(interactions: .edit)
        .onDeleteCommand { remove(goal) }
        .contextMenu {
            Button("Remove Goal") { remove(goal) }
        }
    }

    private func remove(_ goal: PracticeReport.SuggestedGoal) {
        goals.removeAll { $0.id == goal.id }
    }
}

#Preview("Three goals suggested, one long") {
    @Previewable @State var goals: [PracticeReport.SuggestedGoal] = [
        .init(
            day: .now.addingTimeInterval(7 * 86_400),
            target: .tempo(song: harborRoad, bpm: 90), cleanInARow: 5, naming: \.name),
        .init(day: .now.addingTimeInterval(14 * 86_400), text: "G to C: 30 in a minute"),
        .init(
            day: .now.addingTimeInterval(21 * 86_400),
            text:
                "Play the whole song through with the click at 80 BPM, then once more without it, keeping the strumming even in the bridge"
        ),
    ]
    Form {
        SuggestedGoalsSection(
            goals: $goals,
            songs: [
                GoalSong(
                    song: harborRoad, name: harborRoad.name, parts: [],
                    basis: "Whole song: best held 84 BPM")
            ],
            cleanInARow: 5)
    }
    .formStyle(.grouped)
    .frame(width: 600)
}

/// Harbor Road, as a report names it.
private let harborRoad = PracticeReport.Song(id: SongID(), name: "Harbor Road")

#Preview("None suggested yet") {
    @Previewable @State var goals: [PracticeReport.SuggestedGoal] = []
    Form { SuggestedGoalsSection(goals: $goals, songs: [], cleanInARow: 5) }
        .formStyle(.grouped)
        .frame(width: 600)
}

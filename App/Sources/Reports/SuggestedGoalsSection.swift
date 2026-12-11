import Reports
import SwiftUI

/// A reviewer's suggested goals: those added, and a button that opens the
/// fields for another. A field on the page would take the keyboard as the
/// window opens, so the fields come when asked for.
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
                Text("By \(goal.day.formatted(date: .abbreviated, time: .omitted)): \(goal.text)")
            }
            Button("Suggest a Goal…") { isAdding = true }
                .popover(isPresented: $isAdding, arrowEdge: .bottom) {
                    SuggestedGoalEntry(songs: songs, cleanInARow: cleanInARow) { goal in
                        goals.append(goal)
                        isAdding = false
                    }
                }
        }
    }
}

#Preview("Two goals suggested") {
    @Previewable @State var goals: [PracticeReport.SuggestedGoal] = [
        .init(
            day: .now.addingTimeInterval(7 * 86_400),
            target: .tempo(song: "Harbor Road", bpm: 90), cleanInARow: 5),
        .init(day: .now.addingTimeInterval(14 * 86_400), text: "G to C: 30 in a minute"),
    ]
    Form {
        SuggestedGoalsSection(
            goals: $goals,
            songs: [
                GoalSong(name: "Harbor Road", parts: [], basis: "Whole song: best held 84 BPM")
            ],
            cleanInARow: 5)
    }
    .formStyle(.grouped)
    .frame(width: 600)
}

#Preview("None suggested yet") {
    @Previewable @State var goals: [PracticeReport.SuggestedGoal] = []
    Form { SuggestedGoalsSection(goals: $goals, songs: [], cleanInARow: 5) }
        .formStyle(.grouped)
        .frame(width: 600)
}

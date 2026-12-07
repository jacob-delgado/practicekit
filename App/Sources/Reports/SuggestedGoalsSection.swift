import Reports
import SwiftUI

/// A reviewer's suggested goals: those added, and a button that opens the
/// fields for another. A field on the page would take the keyboard as the
/// window opens, so the fields come when asked for.
struct SuggestedGoalsSection: View {
    @Binding var goals: [PracticeReport.SuggestedGoal]
    @State private var isAdding = false
    @State private var text = ""
    /// A week out: a goal is for the next lesson, not today.
    @State private var day = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now

    var body: some View {
        Section("Suggested goals") {
            ForEach(goals) { goal in
                Text("\(goal.day.formatted(date: .abbreviated, time: .omitted)): \(goal.text)")
            }
            Button("Suggest a Goal…") { isAdding = true }
                .popover(isPresented: $isAdding, arrowEdge: .bottom) { entry }
        }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 10) {
            DatePicker("For", selection: $day, displayedComponents: .date)
            HStack {
                TextField("Goal", text: $text, prompt: Text("Verse at 90 BPM"))
                    .accessibilityLabel("Goal")
                    .onSubmit(add)
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(isBlank)
            }
        }
        .padding(12)
        .frame(minWidth: 340)
        .fixedSize()
    }

    private var isBlank: Bool { text.trimmingCharacters(in: .whitespaces).isEmpty }

    private func add() {
        guard !isBlank else { return }
        goals.append(.init(day: day, text: text))
        text = ""
        isAdding = false
    }
}

#Preview("Two goals suggested") {
    @Previewable @State var goals: [PracticeReport.SuggestedGoal] = [
        .init(day: .now.addingTimeInterval(7 * 86_400), text: "Verse at 90 BPM"),
        .init(day: .now.addingTimeInterval(14 * 86_400), text: "G to C: 30 in a minute"),
    ]
    Form { SuggestedGoalsSection(goals: $goals) }
        .formStyle(.grouped)
        .frame(width: 600)
}

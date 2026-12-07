import Journal
import Library
import SwiftUI

/// Adding a goal: free text, or a number to reach today (a tempo to play
/// clean at, clean reps in a row, minutes of practice), which Today then
/// tracks and checks off once met.
struct GoalEntry: View {
    @Bindable var model: TodayModel
    let add: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Kind", selection: $model.newGoalKind) {
                Text("Text").tag(Goal.Kind.text)
                Text("Tempo").tag(Goal.Kind.tempo)
                Text("Clean Streak").tag(Goal.Kind.streak)
                Text("Minutes").tag(Goal.Kind.time)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            HStack {
                field
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.newGoalText == nil)
            }
        }
        .padding(12)
        // As wide as its content: a fixed width cut off the four kinds
        // and the field's start.
        .frame(minWidth: 380)
        .fixedSize()
    }

    @ViewBuilder
    private var field: some View {
        switch model.newGoalKind {
        case .text:
            TextField("Goal", text: $model.newGoal, prompt: Text("Verse at 80 BPM"))
                .onSubmit(add)
        case .tempo: number(before: "Clean at", after: "BPM")
        case .streak: number(before: nil, after: "clean in a row")
        case .time: number(before: nil, after: "minutes of practice")
        }
    }

    private func number(before: String?, after: String) -> some View {
        HStack(spacing: 6) {
            if let before { Text(before) }
            TextField("Target", value: $model.newGoalTarget, format: .number)
                .frame(width: 56)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel([before, after].compactMap { $0 }.joined(separator: " … "))
                .onSubmit(add)
            Text(after)
            Spacer()
        }
    }
}

#Preview("A goal in words, empty") {
    GoalEntry(model: TodayModel(journal: nil, problems: LibraryProblems())) {}
}

#Preview("A goal in words, typed") {
    let model = TodayModel(journal: nil, problems: LibraryProblems())
    model.newGoal = "Play the bridge without looking, then the outro at full speed"
    return GoalEntry(model: model) {}
}

#Preview("A tempo goal") {
    let model = TodayModel(journal: nil, problems: LibraryProblems())
    model.newGoalKind = .tempo
    model.newGoalTarget = 80
    return GoalEntry(model: model) {}
}

#Preview("Minutes of practice") {
    let model = TodayModel(journal: nil, problems: LibraryProblems())
    model.newGoalKind = .time
    model.newGoalTarget = 20
    return GoalEntry(model: model) {}
}

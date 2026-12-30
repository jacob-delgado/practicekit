import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// Adding a goal: in words, or a number to reach today (a tempo to play
/// clean at, clean reps in a row, minutes of practice), which Today then
/// tracks and checks off once met. A tempo or a streak is for one of
/// today's items (`choices`), and only its reps count.
struct GoalEntry: View {
    @Bindable var model: TodayModel
    let choices: [GoalChoice]
    let add: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Kind", selection: $model.newGoalKind) {
                Text("In Words").tag(Goal.Kind.text)
                Text("Tempo").tag(Goal.Kind.tempo)
                Text("Clean Streak").tag(Goal.Kind.streak)
                Text("Minutes").tag(Goal.Kind.time)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if model.newGoalKind == .tempo || model.newGoalKind == .streak {
                itemChoice
            }
            HStack {
                field
                Button("Add", action: add)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.newGoalAim == nil)
            }
            if model.newGoalKind == .tempo { noTempoNote }
        }
        .padding(12)
        .onChange(of: choices, initial: true) { model.keepGoalChoice(in: choices) }
        // As wide as its content: a fixed width cut off the four kinds
        // and the field's start.
        .frame(minWidth: 380)
        .fixedSize()
    }

    @ViewBuilder
    private var field: some View {
        switch model.newGoalKind {
        case .text:
            TextField("Goal", text: $model.newGoal, prompt: Text("Play the bridge without looking"))
                .onSubmit(add)
        case .tempo:
            number(
                before: "\(model.rules.cleanToPass) clean in a row at",
                after: tempoUnit == .percentOfFullSpeed ? "% of full speed" : "BPM")
        case .streak: number(before: nil, after: "clean in a row")
        case .time: number(before: nil, after: "minutes of practice")
        }
    }

    /// What a tempo goal on the item chosen is typed in.
    private var tempoUnit: TempoGoalUnit { model.newGoalFor?.tempoUnit ?? .bpm }

    /// Why a tempo goal on a song with no tempo is a share of full speed,
    /// and how to aim at a BPM instead.
    @ViewBuilder
    private var noTempoNote: some View {
        if let choice = model.newGoalFor, choice.tempoUnit == .percentOfFullSpeed {
            let song = choice.songName ?? "This song"
            Text(
                "\(song) has no tempo yet, so this goal is a share of full speed. To aim at a BPM, open it in the player, which finds its tempo or lets you set one."
            )
            // Primary: secondary gray measured 3.95:1 here in light mode,
            // under the 4.5:1 text needs (App/CLAUDE.md).
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 360, alignment: .leading)
        }
    }

    /// What the goal is for: one of today's items.
    @ViewBuilder
    private var itemChoice: some View {
        if choices.isEmpty {
            Text("Choose a song, a scale or a chord change for today, then set its goal.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 360, alignment: .leading)
        } else {
            Picker("For:", selection: $model.newGoalFor) {
                ForEach(choices, id: \.self) { Text($0.name).tag(Optional($0)) }
            }
            .pickerStyle(.radioGroup)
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
    GoalEntry(
        model: TodayModel(
            for: nil, journal: PreviewLibrary.inMemoryJournal(),
            problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel()),
        choices: []
    ) {}
}

#Preview("A goal in words, typed") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoal = "Play the bridge without looking, then the outro at full speed"
    return GoalEntry(model: model, choices: []) {}
}

#Preview("A tempo goal") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoalKind = .tempo
    model.newGoalTarget = 80
    return GoalEntry(model: model, choices: previewChoices) {}
}

#Preview("A tempo goal, nothing chosen for today") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoalKind = .tempo
    return GoalEntry(model: model, choices: []) {}
}

#Preview("A tempo goal on a song with no tempo") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoalKind = .tempo
    model.newGoalTarget = 80
    let noTempo = GoalChoice(
        item: .section(id: SectionID()), name: "Harbor Road, Verse", songTempo: SongTempo(),
        songName: "Harbor Road")
    return GoalEntry(model: model, choices: [noTempo]) {}
}

#Preview("A clean streak") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoalKind = .streak
    model.newGoalTarget = 10
    return GoalEntry(model: model, choices: previewChoices) {}
}

private let previewChoices = [
    GoalChoice(
        item: .section(id: .verse), name: "Harbor Road, Verse",
        songTempo: SongTempo(foundBPM: 92), songName: "Harbor Road"),
    GoalChoice(item: .scale(id: "A-minorPentatonic-1"), name: "A minor pentatonic, box 1"),
    GoalChoice(item: .change(id: "G→C"), name: "G to C"),
]

#Preview("Minutes of practice") {
    let model = TodayModel(
        for: nil, journal: PreviewLibrary.inMemoryJournal(),
        problems: LibraryProblems().owned(by: nil), preferences: PreferencesModel())
    model.newGoalKind = .time
    model.newGoalTarget = 20
    return GoalEntry(model: model, choices: []) {}
}

import Journal
import Reports
import SwiftUI

/// A goal a reviewer suggests, as Today's goals are set: in words, or a
/// number to reach (a tempo to play clean at, clean runs in a row,
/// minutes of practice) that the person's Today tracks and checks off
/// once met, by a day. A tempo or a streak is for a song the report
/// practiced. The goal's own field takes the keys as it opens, and the
/// day comes last: first, it took them, and arrow keys moved the date.
struct SuggestedGoalEntry: View {
    /// The songs a tempo or streak can be for.
    let songs: [String]
    /// The clean runs in a row a tempo is held for.
    let cleanInARow: Int
    let add: (PracticeReport.SuggestedGoal) -> Void
    @State private var kind: Goal.Kind
    @State private var text = ""
    @State private var number: Int?
    @State private var song: String?
    /// A week out: a goal is for the next lesson, not today.
    @State private var day = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @FocusState private var isFieldFocused: Bool

    /// An entry of `kind` at first, for one of `songs`, the first chosen.
    init(
        songs: [String], cleanInARow: Int, kind: Goal.Kind = .text,
        add: @escaping (PracticeReport.SuggestedGoal) -> Void
    ) {
        self.songs = songs
        self.cleanInARow = cleanInARow
        self.add = add
        _kind = State(initialValue: kind)
        _song = State(initialValue: songs.first)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Kind", selection: $kind) {
                Text("In Words").tag(Goal.Kind.text)
                Text("Tempo").tag(Goal.Kind.tempo)
                Text("Clean Streak").tag(Goal.Kind.streak)
                Text("Minutes").tag(Goal.Kind.time)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if kind == .tempo || kind == .streak {
                songChoice
            }
            field
            HStack {
                // Today or later: the person takes it in after it's sent.
                DatePicker(
                    "By", selection: $day, in: Calendar.current.startOfDay(for: .now)...,
                    displayedComponents: .date
                )
                // The Mac shows the title beside the picker without naming
                // it; VoiceOver needs the name on it.
                .accessibilityLabel("Due by")
                .fixedSize()
                Spacer()
                Button("Add", action: addGoal)
                    .keyboardShortcut(.defaultAction)
                    .disabled(goal == nil)
            }
        }
        .defaultFocus($isFieldFocused, true)
        // A number typed for one kind isn't one for another: 90 under
        // Tempo would otherwise offer "90 minutes of practice".
        .onChange(of: kind) {
            number = nil
            isFieldFocused = true
        }
        .padding(12)
        // As wide as its content, as Today's entry: a fixed width cut off
        // the four kinds.
        .frame(minWidth: 380)
        .fixedSize()
    }

    @ViewBuilder
    private var field: some View {
        switch kind {
        case .text:
            TextField("Goal", text: $text, prompt: Text("Play the bridge without looking"))
                .accessibilityLabel("Goal")
                .focused($isFieldFocused)
                .onSubmit(addGoal)
        case .tempo: numberField(before: "\(cleanInARow) clean in a row at", after: "BPM")
        case .streak: numberField(before: nil, after: "clean in a row")
        case .time: numberField(before: nil, after: "minutes of practice")
        }
    }

    /// The song a tempo or streak is for.
    @ViewBuilder
    private var songChoice: some View {
        if songs.isEmpty {
            Text("A tempo or clean streak is for a song, and none was practiced in these days.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 360, alignment: .leading)
        } else {
            Picker("Song:", selection: $song) {
                ForEach(songs, id: \.self) { Text($0).tag(Optional($0)) }
            }
            .pickerStyle(.radioGroup)
        }
    }

    private func numberField(before: String?, after: String) -> some View {
        HStack(spacing: 6) {
            if let before { Text(before) }
            TextField("Target", value: $number, format: .number)
                .frame(width: 56)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel([before, after].compactMap { $0 }.joined(separator: " … "))
                .focused($isFieldFocused)
                .onSubmit(addGoal)
            Text(after)
            Spacer()
        }
    }

    /// The goal as it will be sent; nil until it has all it needs.
    private var goal: PracticeReport.SuggestedGoal? {
        guard kind != .text else {
            let words = text.trimmingCharacters(in: .whitespaces)
            return words.isEmpty ? nil : .init(day: day, text: words)
        }
        return PracticeReport.SuggestedGoal.Target(kind: kind, number: number, song: song).map {
            .init(day: day, target: $0, cleanInARow: cleanInARow)
        }
    }

    private func addGoal() {
        guard let goal else { return }
        add(goal)
    }
}

#Preview("A goal in words") {
    SuggestedGoalEntry(songs: previewSongs, cleanInARow: 5) { _ in }
}

#Preview("A tempo goal") {
    SuggestedGoalEntry(songs: previewSongs, cleanInARow: 5, kind: .tempo) { _ in }
}

#Preview("A tempo goal, no song practiced") {
    SuggestedGoalEntry(songs: [], cleanInARow: 5, kind: .tempo) { _ in }
}

#Preview("A clean streak") {
    SuggestedGoalEntry(songs: previewSongs, cleanInARow: 5, kind: .streak) { _ in }
}

#Preview("Minutes of practice") {
    SuggestedGoalEntry(songs: previewSongs, cleanInARow: 5, kind: .time) { _ in }
}

private let previewSongs = [
    "Harbor Road", "Morning Light",
    "The Long Way Back Home Through the Valley (Live at the Village Hall, Acoustic)",
]

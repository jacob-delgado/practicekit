import Journal
import Library
import Practice
import SwiftUI

/// Today: the song, how long, the plan, the goals and the week, then Start
/// Session (docs/design.md, *Today*).
struct TodayView: View {
    @Bindable var model: TodayModel
    let person: Person?
    let songs: [Song]
    let start: () -> Void
    /// Read so the planned steps redraw when Settings turns the break on or off.
    @AppStorage(AppSettings.breakReminder) private var plansBreaks = true
    @State private var isPickingSong = false
    @State private var isAddingGoal = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Today").font(.pageTitle)
                songWidget
                if model.isSongStuck { notMoving }
                length
                if !model.plan.isEmpty { plan }
                fromReviewer
                goals
                week
                Button("Start Session", action: start)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
                    .disabled(model.minutes == nil || person == nil)
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Start Session", systemImage: "play.circle", action: start)
                    .disabled(model.minutes == nil || person == nil)
                    .help(
                        model.minutes == nil
                            ? "Choose how long you plan to practice first" : "Start Session")
            }
        }
        .task(id: person?.id) { model.refresh(for: person) }
        .sheet(isPresented: $isPickingSong) {
            SongPickerSheet(songs: songs.filter(\.isPlayable), selection: $model.songPath)
        }
    }

    private var chosenSong: Song? { songs.first { $0.relativePath == model.songPath } }

    private var songWidget: some View {
        Button {
            isPickingSong = true
        } label: {
            HStack(spacing: 16) {
                CoverArtView(url: chosenSong?.coverArt, fallbackSymbol: "music.note", size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Song to work on today").font(.headline)
                    Text(
                        chosenSong?.name
                            ?? (songs.isEmpty ? "Import a song to practice with" : "Choose a song"))
                }
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .padding(12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .disabled(songs.isEmpty)
        .accessibilityLabel(
            "Song to work on today: \(chosenSong?.name ?? (songs.isEmpty ? "import a song to practice with" : "none chosen"))"
        )
    }

    private var length: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How long do you plan to practice?").font(.headline)
            HStack {
                ForEach(PlannedLength.presets, id: \.self) { minutes in
                    Toggle(
                        "\(minutes) min",
                        isOn: Binding(
                            get: { model.length == .preset(minutes) },
                            set: { if $0 { model.length = .preset(minutes) } })
                    )
                    .toggleStyle(.button)
                }
                Toggle(
                    "Other",
                    isOn: Binding(
                        get: { model.length.isOther },
                        set: { if $0 { model.length.chooseOther() } })
                )
                .toggleStyle(.button)
            }
            if case .other(let minutes) = model.length {
                Stepper(
                    "\(minutes) minutes",
                    value: Binding(get: { minutes }, set: { model.length.setOther($0) }),
                    in: PlannedLength.otherRange)
            }
            Text("The plan is an intention: going over or under is fine.")
        }
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Plan").font(.headline)
            ForEach(Array(model.plan.enumerated()), id: \.offset) { _, step in
                HStack {
                    Text(step.kind.title)
                    Spacer()
                    Text("\(step.minutes) min").monospacedDigit()
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plan")
    }

    /// A reviewer's suggestions, each accepted or declined by the person.
    @ViewBuilder
    private var fromReviewer: some View {
        if !model.suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("From your teacher").font(.headline)
                ForEach(model.suggestions) { suggestion in
                    HStack {
                        Text(describe(suggestion)).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Decline") { model.answer(suggestion, accept: false, for: person) }
                            .accessibilityLabel("Decline: \(describe(suggestion))")
                        Button("Accept") { model.answer(suggestion, accept: true, for: person) }
                            .accessibilityLabel("Accept: \(describe(suggestion))")
                    }
                }
            }
        }
    }

    private func describe(_ suggestion: ReportSuggestion) -> String {
        switch suggestion.kind {
        case .goal:
            "\(suggestion.author) suggests a goal: \(suggestion.text)"
        case .status:
            "\(suggestion.author) marks \(URL(filePath: suggestion.songPath).lastPathComponent) as \(SongProgress.Status(rawValue: suggestion.status).map(SongStatusModel.title) ?? suggestion.status)"
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's goals").font(.headline)
            if model.goals.isEmpty {
                Text("Suggested by PracticeKit: \(model.suggestedGoal).")
            }
            ForEach(model.goals) { goal in
                HStack {
                    Toggle(
                        goal.text,
                        isOn: Binding(
                            get: { goal.isDone }, set: { _ in model.toggle(goal, for: person) }))
                    Text(Self.source(goal.source))
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") {
                        model.remove(goal, for: person)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(goal.text)")
                }
            }
            // A button that opens a field, not a field on the page: a field
            // there takes focus and with it Space and Return.
            Button("Add a Goal…") { isAddingGoal = true }
                .popover(isPresented: $isAddingGoal, arrowEdge: .bottom) {
                    HStack {
                        TextField("Goal", text: $model.newGoal, prompt: Text("Verse at 80 BPM"))
                            .frame(width: 240)
                            .onSubmit(addGoal)
                        Button("Add", action: addGoal)
                            .disabled(model.newGoal.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding(12)
                }
        }
    }

    /// Five practice days without a pass: the method says drop back and
    /// rebuild (docs/design.md, *Struggling help*).
    private var notMoving: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Not moving yet", systemImage: "tortoise").font(.headline)
            Text(
                "\(model.rules.stuckDays) practice days on this song without \(model.rules.cleanToPass) clean in a row. Drop back and rebuild: slow down \(model.rules.tempoDown) BPM, loop a smaller part, and hear it first."
            )
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }

    private var week: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This week").font(.headline)
            HStack(spacing: 12) {
                ForEach(model.week, id: \.self) { day in
                    let kind = dayKind(day)
                    let lesson = model.lessonDays.contains(day)
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                        Image(systemName: kind.symbol)
                            .foregroundStyle(kind.isPractice ? .green : .secondary)
                            .accessibilityHidden(true)
                        Image(systemName: "graduationcap.fill")
                            .font(.caption2)
                            .foregroundStyle(.purple)
                            .opacity(lesson ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        "\(day.formatted(.dateTime.weekday(.wide))): \(kind.description)\(lesson ? ", lesson day" : "")"
                    )
                    .accessibilityAddTraits(.isStaticText)
                }
            }
            Text("\(model.practicedDays.count) of \(model.rules.weeklyDays) practice days")
        }
    }

    /// A day of the week: a full or short practice day, a rest day (past,
    /// with no practice), or one still to come.
    private enum DayKind {
        case full, short, rest, ahead

        var symbol: String {
            switch self {
            case .full: "checkmark.circle.fill"
            case .short: "circle.lefthalf.filled"
            case .rest: "moon.zzz"
            case .ahead: "circle"
            }
        }

        var isPractice: Bool { self == .full || self == .short }

        var description: String {
            switch self {
            case .full: "a full practice day"
            case .short: "a short practice day"
            case .rest: "a rest day"
            case .ahead: "not yet"
            }
        }
    }

    private func dayKind(_ day: Date) -> DayKind {
        if model.fullDays.contains(day) { return .full }
        if model.practicedDays.contains(day) { return .short }
        return day < model.today ? .rest : .ahead
    }

    private func addGoal() {
        model.addGoal(for: person)
        isAddingGoal = false
    }

    private static func source(_ source: Goal.Source) -> String {
        switch source {
        case .person: "added by you"
        case .teacher: "from your teacher"
        case .suggested: "suggested by PracticeKit"
        }
    }
}

/// Every playable song, to choose the one to work on today.
struct SongPickerSheet: View {
    let songs: [Song]
    @Binding var selection: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song").font(.title2.bold())
            List(songs, selection: $selection) { song in
                Label {
                    Text(song.name)
                } icon: {
                    CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
                }
                .tag(Optional(song.relativePath))
            }
            .frame(minHeight: 240)
            .accessibilityLabel("Songs to choose from")
            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }
}

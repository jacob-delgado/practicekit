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
    /// Opens the import panel, for a library with no song to work on.
    let importSongs: () -> Void
    /// Read so the planned steps redraw when Settings turns the break on or off.
    @AppStorage(AppSettings.breakReminder) private var plansBreaks = true
    @State private var isPickingSong = false
    @State private var isAddingGoal = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Today").font(.pageTitle)
                workOn
                if model.isSongStuck { notMoving }
                length
                PlanSummary(
                    state: model.planState, targets: model.targets(songs: songs),
                    title: model.planTitle, sittingNote: model.sittingNote,
                    sittings: model.daySittings, chooseSittings: { model.daySittings = $0 },
                    songs: songs,
                    edit: model.editPlan, reset: model.resetPlan)
                fromReviewer
                goals
                WeekStrip(model: model)
                Button("Start Session", action: start)
                    .keyboardShortcut(.defaultAction)
                    .controlSize(.large)
                    .disabled(model.draft == nil || person == nil)
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Start Session", systemImage: "play.circle", action: start)
                    .disabled(model.draft == nil || person == nil)
                    .help(
                        model.draft == nil
                            ? "Choose what to work on and how long first" : "Start Session")
            }
        }
        .task(id: person?.id) { model.refresh(for: person) }
        .onChange(of: plansBreaks) { model.replan() }
        .onChange(of: songs.map(\.id), initial: true) { model.check(songs) }
        .focusedSceneValue(\.today, model)
        .focusedSceneValue(
            \.lessonToday,
            LessonToday(isLesson: model.isLessonToday, toggle: model.toggleLessonToday)
        )
        .sheet(isPresented: $model.isEditingPlan) {
            if let draft = model.draft {
                EditPlanSheet(
                    draft: draft, offered: model.offeredSteps, detail: detail, done: edited)
            }
        }
        .sheet(isPresented: $isPickingSong) {
            SongPickerSheet(songs: songs.filter(\.isPlayable)) { path, part in
                model.chooseSong(path, part: part)
            }
        }
    }

    /// Edit Plan's answer: the plan as edited, or nil when cancelled.
    private func edited(_ draft: PlanDraft?) {
        if let draft { model.keep(draft) }
        model.isEditingPlan = false
    }

    private func detail(_ step: PracticeStep) -> String? {
        step.detail(targets: model.targets(songs: songs), on: .now, songs: songs)
    }

    /// What to work on: a song or a section, drills, or both.
    private var workOn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What do you want to work on?").font(.headline)
            Text("A song, drills, or both.")
            SongToWorkOn(
                model: model, songs: songs, choose: { isPickingSong = true },
                importSongs: importSongs)
            DrillRows(model: model)
        }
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
                PlusMinus(
                    "Minutes", value: Binding(get: { minutes }, set: { model.length.setOther($0) }),
                    in: PlannedLength.otherRange,
                    names: .init(fewer: "Fewer Minutes", more: "More Minutes"),
                    text: "\(minutes) minutes")
            }
        }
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
                HStack {
                    Text("Suggested by PracticeKit: \(model.suggestedGoal).")
                    Button("Add It") { model.addSuggested(model.suggestedGoal, for: person) }
                        .accessibilityLabel("Add the suggested goal: \(model.suggestedGoal)")
                }
            }
            ForEach(model.goals) { goal in
                HStack {
                    Toggle(
                        goal.text,
                        isOn: Binding(
                            get: { goal.isDone }, set: { _ in model.toggle(goal, for: person) }))
                    Text(Self.source(goal.source))
                    if let progress = model.progress(of: goal) {
                        Text(progress).monospacedDigit()
                    }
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
                    GoalEntry(model: model, choices: model.goalChoices(songs: songs), add: addGoal)
                }
        }
    }

    /// The chosen song's full speed, which the method's steps are a share of.
    private var fullSpeed: Int? {
        songs.first { $0.relativePath == model.songPath }?.info.fullSpeedBPM
    }

    private var rebuildGoal: String { model.rebuildGoal(fullSpeed: fullSpeed) }

    /// Five practice days without a pass: the method says drop back and
    /// rebuild (docs/design.md, *Struggling help*).
    private var notMoving: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Not moving yet", systemImage: "tortoise").font(.headline)
            Text(
                (model.isStuckByTempo
                    ? "\(model.rules.stuckDays) practice days on this song without a faster clean tempo."
                    : "\(model.rules.stuckDays) practice days on this song without \(model.rules.cleanToPass) clean in a row.")
                    + " Drop back and rebuild: slow down \(model.rules.tempoDown(forFullSpeed: fullSpeed)) BPM, loop a smaller part, and hear it first."
            )
            .fixedSize(horizontal: false, vertical: true)
            if !model.goals.contains(where: { $0.text == rebuildGoal }) {
                Button("Add as Today's Goal") { model.addSuggested(rebuildGoal, for: person) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Not moving yet")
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

/// Today's song to work on: the one chosen, or a way to choose one; with
/// none that can play, Import Songs… instead of a row that can't be chosen.
private struct SongToWorkOn: View {
    let model: TodayModel
    let songs: [Song]
    /// Opens the song picker.
    let choose: () -> Void
    let importSongs: () -> Void

    var body: some View {
        HStack(alignment: .center) {
            if songs.contains(where: \.isPlayable) { chooser } else { importer }
            if model.songPath != nil {
                Button("Remove Song", systemImage: "xmark.circle") { model.clearSong() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Work on drills only")
            }
        }
    }

    private var chooser: some View {
        Button(action: choose) {
            HStack(spacing: 16) {
                CoverArtView(url: chosenSong?.coverArt, fallbackSymbol: "music.note", size: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Song to work on today").font(.headline)
                    Text(chosenName ?? "Choose a song (optional)")
                }
                Spacer()
                Image(systemName: "chevron.right").accessibilityHidden(true)
            }
            .padding(12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .accessibilityLabel("Song to work on today: \(chosenName ?? "none chosen")")
    }

    private var importer: some View {
        HStack(spacing: 16) {
            CoverArtView(url: nil, fallbackSymbol: "music.note", size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Song to work on today").font(.headline)
                Text(
                    songs.isEmpty
                        ? "Import a song to practice with it. The drills below don't need one."
                        : "No song can play yet: import one, or open a song in the sidebar and import it again."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Button("Import Songs…", action: importSongs)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Song to work on today")
    }

    private var chosenSong: Song? { songs.first { $0.relativePath == model.songPath } }

    /// "Song A" or "Song A, Chorus".
    private var chosenName: String? {
        guard let name = chosenSong?.name else { return nil }
        return model.focus.song?.part.map { "\(name), \($0.name)" } ?? name
    }
}

/// Every playable song and its sections, to choose what to work on today:
/// a whole song, or one section of it, a verse or a chorus (docs/design.md,
/// *Today*: "a picker of every playable song and its sections").
struct SongPickerSheet: View {
    let songs: [Song]
    let choose: (String, SongSection?) -> Void
    /// A song's parts that can be chosen: its confirmed sections, as kept
    /// beside it.
    var parts: (Song) -> [SongSection] = {
        SongSections.peek(from: $0.folder).all.filter(\.isConfirmed)
    }
    @Environment(\.dismiss) private var dismiss
    @State private var sections: [Song.ID: [SongSection]] = [:]
    @State private var selection: Choice?

    /// A row: a song, or one of its sections.
    private struct Choice: Hashable {
        let path: String
        let sectionID: UUID?
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose a Song or a Section").font(.title2.bold())
            if songs.isEmpty {
                Text(
                    "No song can play yet: import one, or import a song again whose stems are gone. Drills don't need a song."
                )
                .fixedSize(horizontal: false, vertical: true)
            } else {
                List(selection: $selection) {
                    ForEach(songs) { song in
                        Label {
                            Text(song.name)
                        } icon: {
                            CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
                        }
                        .tag(Choice(path: song.relativePath, sectionID: nil))
                        ForEach(sections[song.id] ?? []) { part in
                            Text(part.name)
                                .padding(.leading, 26)
                                .accessibilityLabel("\(song.name), \(part.name)")
                                .tag(Choice(path: song.relativePath, sectionID: part.id))
                        }
                    }
                }
                .frame(minHeight: 240)
                .accessibilityLabel("Songs to choose from")
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Done") {
                    if let selection {
                        let part = songs.first { $0.relativePath == selection.path }
                            .flatMap { sections[$0.id] }?
                            .first { $0.id == selection.sectionID }
                        choose(selection.path, part)
                    }
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(selection == nil)
            }
        }
        .padding(20)
        .frame(width: 420)
        .task {
            sections = songs.reduce(into: [:]) { sections, song in
                sections[song.id] = parts(song)
            }
        }
    }
}

#Preview("Nothing chosen yet") {
    let library = PreviewLibrary.practiced()
    return todayPreview(TodayModel.preview(library), library, songs: PreviewLibrary.songs)
}

#Preview("A plan, goals and a teacher's suggestion") {
    let library = PreviewLibrary.practiced()
    addGoalsAndSuggestion(to: library)
    let model = TodayModel.preview(
        library, length: .preset(30), song: PreviewLibrary.typicalSong,
        drills: [.warmUp, .scale, .changes])
    return todayPreview(model, library, songs: PreviewLibrary.songs)
}

#Preview("A plan, dark") {
    let library = PreviewLibrary.practiced()
    let model = TodayModel.preview(
        library, length: .preset(30), song: PreviewLibrary.longTitleSong,
        drills: [.warmUp, .scale, .changes])
    return todayPreview(model, library, songs: PreviewLibrary.songs)
        .preferredColorScheme(.dark)
}

#Preview("Not moving yet") {
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.typicalSong
    practiceWithoutProgress(on: song, in: library)
    let model = TodayModel.preview(library, length: .preset(15), song: song)
    return todayPreview(model, library, songs: PreviewLibrary.songs)
}

#Preview("No songs yet") {
    let library = PreviewLibrary.empty()
    return todayPreview(TodayModel.preview(library), library, songs: [])
}

#Preview("Songs, but none can play") {
    let library = PreviewLibrary.empty()
    return todayPreview(
        TodayModel.preview(library), library, songs: [PreviewLibrary.stemsDeletedSong])
}

#Preview("Songs and their sections") {
    SongPickerSheet(
        songs: PreviewLibrary.playableSongs, choose: { _, _ in },
        parts: { song in
            guard song == PreviewLibrary.typicalSong else { return [] }
            return [
                SongSection(name: "Verse", start: 12, end: 41),
                SongSection(name: "Chorus", start: 41, end: 63),
            ]
        })
}

#Preview("No song can play yet") {
    SongPickerSheet(songs: [], choose: { _, _ in })
}

/// Today on `model`, for `library`'s person, as the main window shows it.
@MainActor
private func todayPreview(
    _ model: TodayModel, _ library: PreviewLibrary, songs: [Song]
) -> some View {
    TodayView(
        model: model, person: library.person, songs: songs, start: {}, importSongs: {}
    )
    .frame(width: 760, height: 900)
}

/// Two goals for today, one done, and a teacher's suggestion waiting for
/// an answer.
@MainActor
private func addGoalsAndSuggestion(to library: PreviewLibrary) {
    guard let journal = library.journal, let person = library.person else { return }
    library.problems.attempt(.notSaved("today's goals")) {
        let verse = try journal.addGoal(
            "Verse at 80 BPM", kind: .text, source: .person, for: person, on: .now)
        try journal.setDone(verse, true)
        try journal.addGoal(
            "Clean at 90 BPM", kind: .tempo, target: 90, source: .teacher, for: person,
            on: .now)
        let suggestion = ReportSuggestion(
            id: UUID(), personID: person.id, author: "Ms. Rivera", kind: .goal)
        suggestion.text = "Play the chorus with the click at 70 BPM"
        suggestion.day = .now
        try journal.receive(suggestion)
    }
}

/// Six practice days on `song` at the same best tempo: the method's sign
/// that it isn't moving.
@MainActor
private func practiceWithoutProgress(on song: Song, in library: PreviewLibrary) {
    for daysAgo in 1...6 {
        library.practice(
            .song, minutes: 10, on: song, at: .now.addingTimeInterval(Double(-daysAgo) * 86_400),
            cleanReps: 1, tempoBPM: 70)
    }
}

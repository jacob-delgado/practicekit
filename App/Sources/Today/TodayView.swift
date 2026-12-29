import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// Today: the song, how long, the plan, the goals and the week, then Start
/// Session (docs/design.md, *Today*).
struct TodayView: View {
    @Bindable var model: TodayModel
    let songs: [Song]
    let start: () -> Void
    /// Opens the import panel, for a library with no song to work on.
    let importSongs: () -> Void
    @State private var isAddingGoal = false
    /// The window's, for Edit › Undo and Redo of a lesson day.
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Today").pageTitleStyle()
                workOn
                if model.isSongStuck { notMoving }
                length
                PlanSummary(
                    plan: model.plan, targets: model.targets(songs: songs),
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
                    .disabled(model.draft == nil || model.person == nil)
            }
            .padding(24)
            .frame(maxWidth: 640, alignment: .leading)
        }
        .navigationTitle("Today")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Start Session", systemImage: "play.circle", action: start)
                    .disabled(model.draft == nil || model.person == nil)
                    .help(
                        model.draft == nil
                            ? "Choose what to work on and how long first" : "Start Session")
            }
        }
        .task { model.refresh() }
        .onAppear { model.lessonUndo.open(on: undoManager) }
        .onChange(of: undoManager) { _, undoManager in model.lessonUndo.open(on: undoManager) }
        .onDisappear { model.lessonUndo.close() }
        .modifier(AsksBeforeUnmarkingALesson(marks: model.lessonMarks))
        .onReceive(NotificationCenter.default.publisher(for: .replyTakenIn)) { note in
            if note.object as? UUID == model.person?.id { model.refresh() }
        }
        // A part chosen may have been removed or renamed in a player, this
        // window's or another's.
        .onReceive(NotificationCenter.default.publisher(for: .libraryChanged)) { _ in
            model.readChosenPart()
        }
        .task(id: model.launchTunedAt) { await model.replanWhenTuningIsDue() }
        // The planned steps redraw when Settings turns the break on or off.
        .onChange(of: model.rules.takesBreaks) { model.replan() }
        .onChange(of: songs.map(\.id), initial: true) { model.check(songs) }
        // On appearing too, as the key may have been confirmed elsewhere.
        .task(id: SongScaleSource(song: model.songID, passed: model.scalesPassed)) {
            model.readSongScale(in: songs)
        }
        .task(id: model.goalPartsSource) { model.readGoalParts(in: songs) }
        .task(id: reviewRunSources) { [sources = reviewRunSources] in
            await model.readReviewLengths(from: sources)
        }
        .focusedSceneValue(\.today, model)
        .focusedSceneValue(
            \.lessonToday,
            LessonDayCommand(
                day: Calendar.current.startOfDay(for: .now), isLesson: model.isLessonToday,
                toggle: model.toggleLessonToday)
        )
        // Closed, the plan catches up with the hour after tuning, which
        // waits while it is being edited.
        .sheet(isPresented: model.showing(.editPlan), onDismiss: model.replan) {
            if let draft = model.draft {
                EditPlanSheet(
                    draft: draft, offered: model.offeredSteps,
                    names: StepNames(targets: model.targets(songs: songs), songs: songs),
                    title: model.planTitle, done: edited)
            }
        }
        .sheet(isPresented: model.showing(.pickSong)) {
            SongPickerSheet(
                songs: songs.filter(\.isPlayable),
                choose: { song, part in model.chooseSong(song, part: part) },
                parts: model.partsToChoose,
                readParts: { model.readPartsToChoose(of: songs.filter(\.isPlayable)) })
        }
    }

    /// Edit Plan's answer: the plan as edited, or nil when cancelled.
    private func edited(_ draft: PlanDraft?) {
        if let draft { model.keep(draft) }
        model.close(.editPlan)
    }

    /// What to work on: a song or a section, drills, or both.
    /// What the plan's reviews are timed from, read again when it changes.
    private var reviewRunSources: [ReviewRunSource?] { model.reviewRunSources(in: songs) }

    private var workOn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("What do you want to work on?").font(.headline)
            Text("A song, drills, or both.")
            SongToWorkOn(
                model: model, songs: songs, choose: { model.open(.pickSong) },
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
                        Button("Decline") { model.answer(suggestion, accept: false) }
                            .accessibilityLabel("Decline: \(describe(suggestion))")
                        Button("Accept") { model.answer(suggestion, accept: true) }
                            .accessibilityLabel("Accept: \(describe(suggestion))")
                    }
                }
            }
        }
    }

    /// "Ms. Lee suggests a goal by Dec 18: Verse by heart", or a song's
    /// new status.
    private func describe(_ suggestion: ReportSuggestion) -> String {
        switch suggestion.kind {
        case .goal:
            let due = suggestion.dueBy.map {
                " by \($0.start(in: .current).formatted(.dateTime.month(.abbreviated).day()))"
            }
            let aim = suggestion.aim.map { model.said($0, songs: songs) } ?? ""
            return "\(suggestion.author) suggests a goal\(due ?? ""): \(aim)"
        case .status:
            let status = suggestion.status.map(SongStatusModel.title) ?? ""
            return "\(suggestion.author) marks \(name(ofSong: suggestion.song)) as \(status)"
        }
    }

    private var goals: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's goals").font(.headline)
            // Not while the song is stuck: "Not moving yet" suggests the
            // day's goal then, and one suggestion is clearer than two.
            if model.goals.isEmpty, !model.isSongStuck,
                let suggested = model.suggestedGoal(songs: songs)
            {
                let said = model.said(suggested, songs: songs)
                HStack {
                    Text("Suggested by PracticeKit: \(said).")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Add It") { model.addSuggested(suggested) }
                        .accessibilityLabel("Add the suggested goal: \(said)")
                }
            }
            ForEach(model.goals) { goal in
                let said = model.said(goal.aim, songs: songs)
                HStack {
                    Toggle(
                        said,
                        isOn: Binding(
                            get: { goal.isDone }, set: { _ in model.toggle(goal) }))
                    Text(Self.source(goal.source))
                    if let due = model.dueDay(of: goal) {
                        Text(due)
                    }
                    if let progress = model.progress(of: goal) {
                        Text(progress).monospacedDigit()
                    }
                    Spacer()
                    Button("Remove", systemImage: "minus.circle") {
                        model.remove(goal)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(said)")
                }
            }
            // A button that opens a field, not a field on the page: a field
            // there takes focus and with it Space and Return.
            Button("Add a Goal…") { isAddingGoal = true }
                .popover(named: "A new goal", isPresented: $isAddingGoal, arrowEdge: .bottom) {
                    GoalEntry(model: model, choices: model.goalChoices(songs: songs), add: addGoal)
                }
        }
    }

    /// The chosen song.
    private var song: Song? { songs.first { $0.id == model.songID } }

    /// What the library calls `song`: its title, or the name a song
    /// without one has, as one gone from the library.
    private func name(ofSong song: SongID?) -> String {
        songs.first { $0.id == song }?.name ?? Song.untitled
    }

    /// The chosen song's full speed, which the method's steps are a share of.
    private var fullSpeed: Int? { song?.tempo.fullSpeedBPM }

    private func addGoal() {
        model.addGoal()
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

/// A song not moving yet, and the way back up.
extension TodayView {
    private var rebuildGoal: Goal.Aim { model.rebuildGoal(songTempo: song?.tempo) }

    /// Five practice days without a pass: the method says drop back and
    /// rebuild (docs/design.md, *Struggling help*), and the plateau is
    /// expected.
    private var notMoving: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Not moving yet", systemImage: "tortoise").font(.headline)
            Text(stuckSentence + " Plateaus are normal." + rebuildSentence)
                .fixedSize(horizontal: false, vertical: true)
            if !model.goals.contains(where: { $0.aim == rebuildGoal }) {
                let said = model.said(rebuildGoal, songs: songs)
                HStack(alignment: .firstTextBaseline) {
                    Text("Goal: \(said).")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Add as Today's Goal") { model.addSuggested(rebuildGoal) }
                        .accessibilityLabel("Add as today's goal: \(said)")
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Not moving yet")
    }

    /// "5 practice days on this song without a clean run faster than 84
    /// BPM", or of a section, "without a clean run of the Chorus faster
    /// than 60 BPM".
    private var stuckSentence: String {
        let days = "\(model.rules.stuckDays) practice days on this song without"
        guard let stuck = model.stuckTempo else {
            return "\(days) \(model.rules.cleanToPass) clean runs in a row."
        }
        let part = stuck.section.map { " of the \($0.name)" } ?? ""
        return "\(days) a clean run\(part) faster than \(stuck.bpm) BPM."
    }

    /// The way back up: the hardest bars at a tempo they can be played
    /// clean at, heard first.
    private var rebuildSentence: String {
        guard let bpm = model.rebuildBPM(fullSpeed: fullSpeed) else {
            let down = model.slowDown(fullSpeed: fullSpeed).words
            return " Drop back and rebuild: slow down \(down), loop the hardest bars,"
                + " and hear them first."
        }
        return " Drop back and rebuild: loop the hardest bars at \(bpm) BPM, and hear them first."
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

#Preview("Not moving yet on a song with no tempo") {
    let library = PreviewLibrary.empty()
    let song = PreviewLibrary.noTempoSong
    practiceWithoutProgress(on: song, in: library)
    let model = TodayModel.preview(library, length: .preset(15), song: song)
    return todayPreview(model, library, songs: [song])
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

/// Today on `model`, for `library`'s person, as the main window shows it.
@MainActor
private func todayPreview(
    _ model: TodayModel, _ library: PreviewLibrary, songs: [Song]
) -> some View {
    TodayView(
        model: model, songs: songs, start: {}, importSongs: {}
    )
    .frame(width: 760, height: 900)
}

/// Two goals for today, one done and one a teacher's that runs through
/// next week, and a teacher's suggestion waiting for an answer.
@MainActor
private func addGoalsAndSuggestion(to library: PreviewLibrary) {
    let journal = library.journal
    guard let person = library.person else { return }
    library.problems.attempt(.notSaved("today's goals")) {
        let verse = try journal.addGoal(
            .words("Memorize the verse"), source: .person, for: person, on: .now)
        try journal.setDone(verse, true)
        try journal.addGoal(
            .minutes(20), source: .teacher, for: person,
            on: .now.addingTimeInterval(-2 * 86_400), by: .now.addingTimeInterval(5 * 86_400))
        let suggestion = ReportSuggestion.Incoming(
            replyItemID: UUID(), author: "Ms. Rivera",
            proposal: .goal(
                .words("Play the chorus with the click at 70 BPM"),
                dueBy: DayNumber(.now.addingTimeInterval(7 * 86_400), in: .current)))
        try journal.receive(suggestion, for: person, sentAt: .now)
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

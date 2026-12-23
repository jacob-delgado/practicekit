import Coaching
import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// Session saved: what happened, then how it felt (docs/design.md,
/// *Session*).
struct SessionSavedSheet: View {
    let model: SessionModel
    /// The session's song, to mark it Able to Play once it can be; nil
    /// without one.
    let song: Song?
    let close: () -> Void
    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @State private var feeling: PracticeSession.Feeling?
    @State private var note = ""
    @State private var isAddingNote = false
    @FocusState private var isEditingNote: Bool

    /// "12 minutes, 30 seconds" practiced, tuning left out, written out as
    /// the quiz's time is, and after a loop was played, "(time on loops
    /// counts)": it counts as any other, which a student who spent it on
    /// one lick doubts. Under a minute, not "0 sec", which reads as
    /// nothing practiced.
    private var time: String {
        guard model.practicedSeconds >= 60 else { return "Under a minute" }
        let time = Self.written(model.practicedSeconds)
        return model.hasPlayedALoop ? "\(time) (time on loops counts)" : time
    }

    /// "Stopped after 7 minutes, 40 seconds of the 15 minutes planned.",
    /// the time played as Time says it, so the two lines agree; before a
    /// minute, not "0 of 15", which reads as nothing practiced; with
    /// only tuning planned, not "of the 0 planned".
    private var stopped: String {
        let planned = model.record.plannedMinutes
        guard planned > 0 else { return "Stopped, with only tuning planned." }
        guard model.practicedSeconds >= 60 else {
            return "Stopped after less than a minute of the \(planned) planned."
        }
        let minutes = Self.written(Double(planned) * 60)
        return "Stopped after \(Self.written(model.practicedSeconds)) of the \(minutes) planned."
    }

    /// `seconds` written out, to the second: "7 minutes, 40 seconds".
    private static func written(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded()).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide))
    }

    /// "Clean at 72 of 92 BPM", "Not clean, at full speed (92 BPM)", or
    /// "Not played": a clean cold run slow is not the same day as one at
    /// full speed.
    private var firstRun: String {
        guard let said = model.firstRunSaid else { return "Not played" }
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    /// "How did Harbor Road feel at 80 BPM?", at the tempo it was last
    /// played at, "about 80 BPM" while the song's tempo is estimated, as
    /// the coach says its runs; "How did the session feel?" without a song.
    private var question: String {
        guard let name = songName else { return "How did the session feel?" }
        let tempo =
            model.record.songTempoBPM.map { " at " + model.sessionSongTempoCertainty.said($0) }
            ?? ""
        return "How did \(name) feel\(tempo)?"
    }

    private var songName: String? { model.songName }

    /// "Harbor Road: 3 at 80 of 92 BPM; 5 in a row passes": what it was
    /// of, as it takes the longest across every step, unless it is the
    /// session's song, which the rest of the sheet is about; and its tempo
    /// against the song's full speed. A count alone doesn't say at what
    /// tempo, nor what passes, and "3 of 5" reads as a failing grade; not
    /// "2 to go", since the count starts again next session. Past 5, the
    /// tempo is the best 5's, as Progress charts it: "8; the best 5 in a
    /// row at 70 of 92 BPM".
    private var cleanRun: String {
        let target = model.rules.cleanToPass
        guard let run = model.longestCleanRun else { return "None" }
        let name = model.itemName(ofStep: run.stepIndex)
        let item = name.flatMap { $0 == songName ? nil : "\($0): " } ?? ""
        guard let bpm = run.heldBPM else {
            return item
                + (run.count < target
                    ? "\(run.count); \(target) in a row passes" : "\(run.count)")
        }
        let tempo = model.tempo(bpm, ofStep: run.stepIndex)
        let held =
            switch run.count {
            case ..<target: "\(run.count) at \(tempo); \(target) in a row passes"
            case target: "\(run.count), at \(tempo)"
            default: "\(run.count); the best \(target) in a row at \(tempo)"
            }
        return item + held
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Session Saved").sheetTitleStyle()
            // First: the news a student most wants, and rarely gets.
            if let milestone = model.coldRunMilestone, let songName {
                ColdRunMilestoneLine(
                    milestone: milestone, songName: songName, markAbleToPlay: markAbleToPlay)
            }
            if model.ending == .stopped {
                Text("\(stopped) What you practiced is kept.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                // On the first line's baseline, as the rows below: after a
                // loop, the time wraps.
                GridRow(alignment: .firstTextBaseline) {
                    Text("Time")
                    // The values take the rest of the width, so a long one
                    // wraps there rather than squeezing its label.
                    Text(time).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Only a song has a cold run: the first play of the day. A
                // later sitting's is its first run, an ordinary rep.
                if model.record.songID != nil {
                    GridRow(alignment: .firstTextBaseline) {
                        Text(model.startsWithDaysColdRun ? "Cold run" : "First run")
                        // Wrapped, not cut short: the guitar comes last.
                        Text(firstRun).fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                // Not "streak": the app's streak is of practice days.
                GridRow(alignment: .firstTextBaseline) {
                    Text("Most clean in a row")
                    // Wrapped, not cut short: what passes comes last.
                    Text(cleanRun).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let goals = model.goalsToday {
                    GridRow {
                        Text("Goals met")
                        Text("\(goals.met) of \(goals.total)")
                    }
                }
            }
            // One question: the song's when there is one, saved for the
            // session too; a lesson is rated on its day in the Journal.
            FeelingChoice(
                question: question, choice: $feeling,
                next: feeling.flatMap { model.nextTempo(after: $0) })
            // A button that opens the field, not a field on the sheet: a
            // field there takes the focus (most of all as the stop question
            // closes), and with it Return (Done).
            if isAddingNote {
                TextField("Note", text: $note, prompt: Text("What broke, and what fixed it?"))
                    .focused($isEditingNote)
                    // Focused once it's on screen: AppKit won't make a field
                    // first responder while it is still being added.
                    .task {
                        try? await Task.sleep(for: .milliseconds(50))
                        isEditingNote = true
                    }
            } else {
                Button("Add a Note…") { isAddingNote = true }
            }
            // One button: a rating left unpicked is skipped, so a
            // Skip beside Done did the same as Done until one was picked.
            HStack {
                Spacer()
                Button("Done", action: done)
                    .keyboardShortcut(.defaultAction)
            }
            // Escape closes it as a Mac sheet closes, keeping what was
            // picked as Done does: nothing here is undone by leaving. A
            // sheet's Escape is its cancel button's key, as nothing in it
            // has the focus `onExitCommand` needs; unseen, as Done does the
            // same.
            .background {
                Button("Close", action: done)
                    .keyboardShortcut(.cancelAction)
                    .hidden()
                    .accessibilityHidden(true)
            }
        }
        .padding(20)
        .frame(width: 420)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Session Saved")
        // Saved as they change, not by Done: quitting, or switching who
        // is practicing, with the sheet up loses neither.
        .onChange(of: feeling) { model.save(feeling: feeling, note: note) }
        .onChange(of: note) { model.save(feeling: feeling, note: note) }
    }
}

extension SessionSavedSheet {
    /// Closes the sheet: what was picked and written is saved already.
    private func done() {
        close()
    }

    /// Moves the song to Able to Play, as Progress does, while it is
    /// neither that nor Mastered; nil once it is, so no button shows.
    private var markAbleToPlay: (() -> Void)? {
        guard let song, let songStatus, songStatus.status(of: song)?.canPlay != true else {
            return nil
        }
        return { songStatus.set(.ableToPlay, for: song) }
    }
}

/// What the cold run did toward playing the song alone, said where the
/// person sees it: a novice rarely opens Progress, where it is charted.
private struct ColdRunMilestoneLine: View {
    let milestone: ColdRunMilestone
    let songName: String
    let markAbleToPlay: (() -> Void)?
    /// Whether Mark as Able to Play was pressed here, so the sheet says it
    /// was done rather than the button vanishing.
    @State private var isMarked = false

    var body: some View {
        switch milestone {
        case .day(let day, let needed):
            TintedIconLabel.success(
                "\(songName): clean cold run at full speed with the song's guitar off, day \(day) of \(needed)."
            )
        case .songLearned:
            VStack(alignment: .leading, spacing: 8) {
                TintedIconLabel.success(
                    "That was the last cold run needed: you can play \(songName). Play it every so often so it stays.",
                    systemImage: "checkmark.seal.fill")
                if isMarked {
                    TintedIconLabel.success("Marked as Able to Play")
                } else if let markAbleToPlay {
                    Button("Mark as Able to Play") {
                        markAbleToPlay()
                        isMarked = true
                    }
                    .help("Move \(songName) to Able to Play")
                }
            }
        }
    }
}

#Preview("Finished, with a song") {
    savedPreview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong) {
        $0.finish()
    }
}

#Preview("The cold run with the guitar off") {
    savedPreview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong, guitar: .silent) {
        $0.finish()
    }
}

#Preview("Finished, after a loop") {
    savedPreview(
        PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong,
        repsOver: .section(id: SectionID(), name: "Chorus", loop: 40...60)
    ) { $0.finish() }
}

#Preview("Finished, the cold run apart from the song's changes") {
    savedPreview(
        PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong, drills: [.warmUp, .changes]
    ) { $0.finish() }
}

// Not on a whole minute, so the two lines are seen to agree.
#Preview("Stopped early") {
    savedPreview(
        PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong, minutes: 7 + 40.0 / 60
    ) {
        $0.askToStop()
        $0.stop()
    }
}

// The earlier days are recorded as UI tests record them, which only a
// debug build has.
#if DEBUG
    #Preview("The cold run that makes the song learned") {
        let library = PreviewLibrary.practiced()
        let song = PreviewLibrary.typicalSong
        // Still Working On, so it can be marked.
        let status = SongStatusModel(
            for: library.person, journal: library.journal,
            problems: library.problems.owned(by: nil))
        let journal = library.journal
        // Heard as a window hears it, so Mark as Able to Play shows.
        journal.onSongStatusChange = { [weak status] in status?.refresh() }
        if let person = library.person,
            let fullSpeed = song.tempo.fullSpeedBPM
        {
            library.problems.attempt(.notSaved("the song's earlier days")) {
                try journal.setStatus(.workingOn, of: song.id, for: person)
                try UITestHistory.practice(
                    UITestHistory.Held(
                        song: song.id, bpm: fullSpeed, after: .playedAlone),
                    by: person, in: journal, before: .now)
            }
        }
        status.refresh()
        return savedPreview(library, song: song, guitar: .silent) { $0.finish() }
            .environment(status)
    }
#endif

#Preview("Drills only, a goal met") {
    let library = PreviewLibrary.practiced()
    let journal = library.journal
    if let person = library.person {
        library.problems.attempt(.notSaved("today's goal")) {
            let goal = try journal.addGoal(
                .words("Warm up slowly"), source: .person, for: person, on: .now)
            try journal.setDone(goal, true)
        }
    }
    return savedPreview(library, song: nil) { $0.finish() }
}

#Preview("A lesson day, a long song title") {
    let library = PreviewLibrary.practiced()
    let journal = library.journal
    if let person = library.person {
        library.problems.attempt(.notSaved("the lesson day")) {
            try journal.setLessonDay(true, on: .now, for: person)
        }
    }
    return savedPreview(library, song: PreviewLibrary.longTitleSong) { $0.finish() }
}

/// Session Saved after a 15-minute session on `song` with `drills`,
/// started `minutes` ago: a clean cold run, then a streak on the song's
/// step over `stretch`, when there is one, played at the song's tempo
/// with the guitar `guitar`; then `end` on the last step.
@MainActor
private func savedPreview(
    _ library: PreviewLibrary, song: Song?, guitar: GuitarPart = .heard,
    drills: [Drill.Slot] = [.warmUp], minutes: Double = 14.5,
    repsOver stretch: PlayedStretch = .wholeSong, end: (SessionModel) -> Void
) -> some View {
    let startedAt = Date.now.addingTimeInterval(-minutes * 60)
    let flow = SessionFlow.preview(library, song: song, drills: drills, startedAt: startedAt)
    if let session = flow.session {
        // The cold run where the plan has it, a step of its own or the
        // song's first, from the start, so the minutes are practice and
        // none tuning; then the reps in the song's step.
        let practiced = session.kinds.firstIndex(of: .song) ?? session.kinds.firstIndex(of: .warmUp)
        session.go(to: practiced ?? 0, at: startedAt)
        // The preview's player loads no song, so how it plays is told
        // here, on the step that shows it, as the player tells it: at
        // full speed.
        let fullSpeed = song?.tempo.fullSpeedBPM
        session.previewShows(
            HowPlayed(
                tempoBPM: fullSpeed, fullSpeedBPM: fullSpeed, guitar: guitar))
        session.record(.clean)
        if let reps = session.kinds.lastIndex(of: .song) { session.go(to: reps) }
        if stretch != .wholeSong {
            session.previewShows(
                HowPlayed(
                    tempoBPM: fullSpeed, fullSpeedBPM: fullSpeed, guitar: guitar,
                    covering: stretch))
        }
        for rep in [Rep.miss, .clean, .clean, .clean] { session.record(rep) }
        session.go(to: session.kinds.count - 1)
        end(session)
    }
    return Group {
        if let session = flow.session {
            SessionSavedSheet(model: session, song: song) {}
        } else {
            Text(flow.problem ?? "The session didn't start.").padding()
        }
    }
}

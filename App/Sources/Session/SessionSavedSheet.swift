import Journal
import Library
import Practice
import SwiftUI

/// Session saved: what happened, then how it felt (docs/design.md,
/// *Session*).
struct SessionSavedSheet: View {
    let model: SessionModel
    let close: () -> Void
    @State private var feeling: PracticeSession.Feeling?
    @State private var songFeeling: PracticeSession.Feeling?
    @State private var lessonFeeling: PracticeSession.Feeling?
    @State private var note = ""
    @State private var isAddingNote = false
    @FocusState private var isEditingNote: Bool

    /// "12 min, 30 sec"; under a minute, not "0 sec", which reads as
    /// nothing practiced.
    private var time: String {
        guard model.elapsed >= 60 else { return "Under a minute" }
        return Duration.seconds(model.elapsed.rounded()).formatted(
            .units(allowed: [.minutes, .seconds]))
    }

    /// "Stopped after 7 of 15 minutes.", and before a minute, not "0 of
    /// 15", which reads as nothing practiced.
    private var stopped: String {
        let planned = model.record.plannedMinutes
        guard model.elapsed >= 60 else {
            return "Stopped after under a minute, of \(planned) planned."
        }
        return "Stopped after \(Int((model.elapsed / 60).rounded())) of \(planned) minutes."
    }

    /// "Clean at 72 of 92 BPM", "Not clean, at full speed (92 BPM)", or
    /// "Not played": a clean cold run slow is not the same day as one at
    /// full speed.
    private var firstRun: String {
        guard let said = model.firstRunSaid else { return "Not played" }
        return said.prefix(1).uppercased() + said.dropFirst()
    }

    /// "3 at 80 BPM; 5 in a row passes": a count alone doesn't say at what
    /// tempo, nor what passes, and "3 of 5" reads as a failing grade; not
    /// "2 to go", since the count starts again next session. Past 5, the
    /// tempo is the best 5's, as Progress charts it: "8; the best 5 in a
    /// row at 70 BPM".
    private var cleanRun: String {
        let target = model.rules.cleanToPass
        guard let run = model.longestCleanRun else { return "None" }
        guard let bpm = run.heldBPM else {
            return run.count < target ? "\(run.count); \(target) in a row passes" : "\(run.count)"
        }
        return switch run.count {
        case ..<target: "\(run.count) at \(bpm) BPM; \(target) in a row passes"
        case target: "\(run.count), at \(bpm) BPM"
        default: "\(run.count); the best \(target) in a row at \(bpm) BPM"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Session Saved").font(.system(.title2, design: .serif, weight: .bold))
            if model.ending == .stopped {
                Text("\(stopped) What you practiced is kept.")
            }
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    Text("Time")
                    Text(time)
                }
                // Only a song has a cold run: the first play of the day. A
                // later sitting's is its first run, an ordinary rep.
                if model.record.songPath != nil {
                    GridRow(alignment: .firstTextBaseline) {
                        Text(model.startsWithDaysColdRun ? "Cold run" : "First run")
                        // Wrapped, not cut short: the guitar comes last.
                        Text(firstRun).fixedSize(horizontal: false, vertical: true)
                    }
                }
                // Not "streak": the app's streak is of practice days.
                GridRow {
                    Text("Most clean in a row")
                    Text(cleanRun)
                }
                if let goals = model.goalsToday {
                    GridRow {
                        Text("Goals met")
                        Text("\(goals.met) of \(goals.total)")
                    }
                }
            }
            FeelingChoice(
                question: "How did the session feel?", subject: "the session", choice: $feeling)
            if let song = model.record.songPath {
                let name = URL(filePath: song).lastPathComponent
                FeelingChoice(
                    question: "How did \(name) feel?", subject: name, choice: $songFeeling)
            }
            if model.isLessonDay {
                FeelingChoice(
                    question: "How was the lesson?", subject: "the lesson", choice: $lessonFeeling)
            }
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
            // One button: a face left unpicked is a rating skipped, so a
            // Skip beside Done did the same as Done until one was picked.
            HStack {
                Spacer()
                Button("Done") {
                    model.save(
                        feeling: feeling, note: note, song: songFeeling, lesson: lessonFeeling)
                    close()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Session Saved")
    }
}

/// A question answered with a face.
private struct FeelingChoice: View {
    let question: String
    /// What is rated, for VoiceOver: "About Right: the session".
    let subject: String
    @Binding var choice: PracticeSession.Feeling?

    var body: some View {
        Text(question).font(.headline)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 16) {
            ForEach(PracticeSession.Feeling.allCases, id: \.self) { option in
                FeelingButton(feeling: option, isChosen: choice == option, subject: subject) {
                    choice = option
                }
            }
        }
        Text(PracticeSession.Feeling.aboutRightMeans)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Too Hard, About Right or Too Easy: a word and a gauge of its own, in
/// one neutral color, since hard isn't bad.
struct FeelingButton: View {
    let feeling: PracticeSession.Feeling
    let isChosen: Bool
    /// What is rated, read after the word; empty when there is one question.
    var subject = ""
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                FeelingSymbol(feeling: feeling)
                    .font(.system(size: 30))
                Text(feeling.word)
            }
            .padding(8)
            .background(
                isChosen ? Color.accentColor.opacity(0.2) : .clear, in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            subject.isEmpty ? feeling.word : "\(feeling.word): \(subject)"
        )
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

extension PracticeSession.Feeling {
    /// How hard it felt, in a word: "Too Hard", "About Right", "Too Easy".
    var word: String {
        switch self {
        case .tooHard: "Too Hard"
        case .aboutRight: "About Right"
        case .tooEasy: "Too Easy"
        }
    }

    /// The word as it reads inside a sentence: "Felt about right."
    var wordInSentence: String { word.lowercased() }

    /// What to aim for, said under the choice: hard is where practice
    /// works, so about right isn't easy.
    static let aboutRightMeans = "About right is hard but doable: some runs clean, some not."
}

/// A gauge whose needle says how hard it felt, low for too easy and high
/// for too hard: a shape for each, in the text's color, so no color says
/// it alone and none reads as good or bad.
struct FeelingSymbol: View {
    let feeling: PracticeSession.Feeling

    var body: some View {
        Image(systemName: Self.symbol(feeling))
            .accessibilityHidden(true)
    }

    private static func symbol(_ feeling: PracticeSession.Feeling) -> String {
        switch feeling {
        case .tooHard: "gauge.with.dots.needle.100percent"
        case .aboutRight: "gauge.with.dots.needle.50percent"
        case .tooEasy: "gauge.with.dots.needle.0percent"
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

#Preview("Finished, the cold run apart from the song's changes") {
    savedPreview(
        PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong, drills: [.warmUp, .changes]
    ) { $0.finish() }
}

#Preview("Stopped early") {
    savedPreview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong) {
        $0.askToStop()
        $0.stop()
    }
}

#Preview("Drills only, a goal met") {
    let library = PreviewLibrary.practiced()
    if let journal = library.journal, let person = library.person {
        library.problems.attempt(.notSaved("today's goal")) {
            let goal = try journal.addGoal(
                "Warm up slowly", kind: .text, source: .person, for: person, on: .now)
            try journal.setDone(goal, true)
        }
    }
    return savedPreview(library, song: nil) { $0.finish() }
}

#Preview("A lesson day, a long song title") {
    let library = PreviewLibrary.practiced()
    if let journal = library.journal, let person = library.person {
        library.problems.attempt(.notSaved("the lesson day")) {
            try journal.setLessonDay(true, on: .now, for: person)
        }
    }
    return savedPreview(library, song: PreviewLibrary.longTitleSong) { $0.finish() }
}

/// Session Saved after a 15-minute session on `song` with `drills`: a
/// clean cold run, then a streak on the song's step, when there is one,
/// played at the song's tempo with the guitar `guitar`; then `end` on the
/// last step.
@MainActor
private func savedPreview(
    _ library: PreviewLibrary, song: Song?, guitar: GuitarPart = .heard,
    drills: [Drill.Slot] = [.warmUp], end: (SessionModel) -> Void
) -> some View {
    let flow = SessionFlow.preview(library, song: song, drills: drills)
    if let session = flow.session {
        // The preview's player loads no song, so how it plays is told
        // here: at full speed.
        let fullSpeed = song?.info.fullSpeedBPM
        session.songPlaying = HowPlayed(
            tempoBPM: fullSpeed, fullSpeedBPM: fullSpeed, guitar: guitar)
        // The cold run where the plan has it, a step of its own or the
        // song's first; then the reps in the song's step.
        let practiced = session.kinds.firstIndex(of: .song) ?? session.kinds.firstIndex(of: .warmUp)
        session.go(to: practiced ?? 0)
        session.record(.clean)
        if let reps = session.kinds.lastIndex(of: .song) { session.go(to: reps) }
        for rep in [Rep.miss, .clean, .clean, .clean] { session.record(rep) }
        session.go(to: session.kinds.count - 1)
        end(session)
    }
    return Group {
        if let session = flow.session {
            SessionSavedSheet(model: session) {}
        } else {
            Text(flow.problem ?? "The session didn't start.").padding()
        }
    }
}

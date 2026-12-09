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
            Faces(question: "How did the session go?", subject: "the session", choice: $feeling)
            if let song = model.record.songPath {
                let name = URL(filePath: song).lastPathComponent
                Faces(question: "How did \(name) go?", subject: name, choice: $songFeeling)
            }
            if model.isLessonDay {
                Faces(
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
private struct Faces: View {
    let question: String
    /// What is rated, for VoiceOver: "Good: the session".
    let subject: String
    @Binding var choice: PracticeSession.Feeling?

    var body: some View {
        Text(question).font(.headline)
            .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 16) {
            ForEach(PracticeSession.Feeling.allCases, id: \.self) { option in
                FaceButton(feeling: option, isChosen: choice == option, subject: subject) {
                    choice = option
                }
            }
        }
    }
}

/// A sad, OK or happy face: red, yellow or green, each with its own mouth
/// and word so the color is never the only difference.
struct FaceButton: View {
    let feeling: PracticeSession.Feeling
    let isChosen: Bool
    /// What is rated, read after the word; empty when there is one question.
    var subject = ""
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            VStack(spacing: 4) {
                Face(feeling: feeling)
                    .frame(width: 40, height: 40)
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
    /// How a session or a lesson felt, in a word: "Rough", "OK", "Good".
    /// Rough, not hard: it says how the session went, not how hard the
    /// song is.
    var word: String {
        switch self {
        case .sad: "Rough"
        case .okay: "OK"
        case .happy: "Good"
        }
    }

    /// The word as it reads inside a sentence: "Felt good.", "Felt OK."
    var wordInSentence: String { self == .okay ? word : word.lowercased() }
}

struct Face: View {
    let feeling: PracticeSession.Feeling

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
            context.fill(Path(ellipseIn: rect), with: .color(color))
            let eye = size.width * 0.08
            for x in [0.35, 0.65] {
                context.fill(
                    Path(
                        ellipseIn: CGRect(
                            x: size.width * x - eye / 2, y: size.height * 0.36, width: eye,
                            height: eye)),
                    with: .color(.black))
            }
            var mouth = Path()
            let left = CGPoint(x: size.width * 0.3, y: size.height * 0.66)
            let right = CGPoint(x: size.width * 0.7, y: size.height * 0.66)
            mouth.move(to: left)
            let bend: Double =
                switch feeling {
                case .sad: -0.12
                case .okay: 0
                case .happy: 0.14
                }
            mouth.addQuadCurve(
                to: right, control: CGPoint(x: size.width * 0.5, y: size.height * (0.66 + bend)))
            context.stroke(mouth, with: .color(.black), lineWidth: 2.5)
        }
        .accessibilityHidden(true)
    }

    /// The approved design's feeling colors (docs/design.md), each with its
    /// dark-mode shade, from the asset catalog.
    private var color: Color {
        switch feeling {
        case .sad: Color("FeelingSad")
        case .okay: Color("FeelingOK")
        case .happy: Color("FeelingHappy")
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

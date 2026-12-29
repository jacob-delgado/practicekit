import Journal
import SwiftUI

/// Whether a day is a lesson day, how the lesson went, and its note.
enum LessonMark: Equatable {
    /// Not a lesson day.
    case notMarked
    /// A lesson day: how the lesson felt, nil until it is rated, and what
    /// was written about it.
    case marked(PracticeSession.Feeling?, note: String = "")

    /// The note's first line with words, for the day closed: "Lesson
    /// notes: Chorus at 80 BPM". Nil on a day without a lesson or without
    /// a note.
    var noteLine: String? {
        guard case .marked(_, let note) = self,
            let first = note.split(whereSeparator: \.isNewline).lazy
                .map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty })
        else { return nil }
        return "Lesson notes: \(first)"
    }
}

/// A lesson day's badge on its row in the journal: "Lesson", or how the
/// lesson felt once rated.
struct LessonBadge: View {
    let feeling: PracticeSession.Feeling?

    var body: some View {
        Label(
            feeling.map { "Lesson felt \($0.wordInSentence)." } ?? "Lesson",
            systemImage: "graduationcap.fill")
    }
}

/// The foot of a day open in the journal: on a lesson day, "How was the
/// lesson?" and its notes, then Mark as Lesson Day, or Unmark Lesson Day.
struct LessonDayControls: View {
    let lesson: LessonMark
    /// Marks the day as a lesson day, or unmarks it.
    let toggleLesson: () -> Void
    /// Saves how hard the day's lesson felt.
    let rateLesson: (PracticeSession.Feeling) -> Void
    /// Keeps the lesson's note, as it's typed.
    let keepNote: (String) -> Void
    /// The journal's focus, which Mark as Lesson Day takes as it equals
    /// the day: a day without practice opened from the calendar, for the
    /// keyboard to mark it. Nil where nothing moves focus here.
    var focus: DayFocus?

    var body: some View {
        if case .marked(let feeling, let note) = lesson {
            // Rated here, on its day, not after practice: a lesson isn't a
            // session, and is often had away from the Mac.
            FeelingChoice(
                question: "How was the lesson?",
                choice: Binding(get: { feeling }, set: { $0.map(rateLesson) }),
                aboutRightMeans: PracticeSession.Feeling.aboutRightLessonMeans)
            LessonNote(saved: note, keep: keepNote)
        }
        let button = Button(
            lesson == .notMarked ? "Mark as Lesson Day" : "Unmark Lesson Day",
            action: toggleLesson)
        if let focus {
            button.focused(focus.focused, equals: focus.day)
        } else {
            button
        }
    }
}

/// A lesson's notes: what the teacher asked to work on, a list most
/// often, so Return starts a new line (``CommentEditor``). Labeled above,
/// as "How was the lesson?" is, since its prompt goes as typing starts;
/// never focused by itself, so the page keeps Space and Return.
private struct LessonNote: View {
    /// The note as the journal has it.
    let saved: String
    /// Keeps the note, as it's typed.
    let keep: (String) -> Void
    /// The note as typed, the field's own: a month read landing as it's
    /// typed never puts older text back. It follows `saved` while the
    /// field isn't typed in, as when Undo puts a note back.
    @State private var typed: String
    @FocusState private var isTyping: Bool

    init(saved: String, keep: @escaping (String) -> Void) {
        self.saved = saved
        self.keep = keep
        _typed = State(initialValue: saved)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Lesson notes").font(.headline)
                // VoiceOver hears the label with the field it names.
                .accessibilityHidden(true)
            CommentEditor(
                name: "Lesson notes",
                prompt: "What did your teacher ask you to work on or remember?", text: $typed
            )
            .focused($isTyping)
            .scrollContentBackground(.hidden)
            .padding(4)
            .background(.background, in: .rect(cornerRadius: 6))
            // The label color's secondary gray, not the separator's,
            // which measured 1.25:1 on white: a field's edge carries
            // meaning, so it meets 3:1 (App/CLAUDE.md). Measured in the
            // previews' renders: 3.95:1 light, 5.92:1 dark.
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.secondary))
            .frame(maxWidth: .infinity, minHeight: 60, maxHeight: 100)
        }
        .onChange(of: typed) { _, typed in
            if typed != saved { keep(typed) }
        }
        .onChange(of: saved) { _, saved in
            if !isTyping { typed = saved }
        }
    }
}

/// Where the journal's keyboard focus goes for a day: `focused` equal to
/// `day`.
struct DayFocus {
    let focused: FocusState<Date?>.Binding
    let day: Date
}

#Preview("A day not marked") {
    VStack(alignment: .leading, spacing: 12) {
        LessonDayControls(
            lesson: .notMarked, toggleLesson: {}, rateLesson: { _ in }, keepNote: { _ in })
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("A lesson day, rated") {
    VStack(alignment: .leading, spacing: 12) {
        LessonBadge(feeling: .tooEasy)
        LessonDayControls(
            lesson: .marked(.tooEasy), toggleLesson: {}, rateLesson: { _ in }, keepNote: { _ in })
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("A lesson day with notes") {
    VStack(alignment: .leading, spacing: 12) {
        LessonBadge(feeling: .aboutRight)
        LessonDayControls(
            lesson: .marked(
                .aboutRight, note: "Chorus at 80 BPM, five clean in a row\nIntro riff, slowly"),
            toggleLesson: {}, rateLesson: { _ in }, keepNote: { _ in })
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

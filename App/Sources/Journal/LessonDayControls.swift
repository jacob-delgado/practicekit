import Journal
import SwiftUI

/// Whether a day is a lesson day, and how the lesson went.
enum LessonMark: Equatable {
    /// Not a lesson day.
    case notMarked
    /// A lesson day: how the lesson felt, nil until it is rated.
    case marked(PracticeSession.Feeling?)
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
/// lesson?", then Mark as Lesson Day, or Unmark Lesson Day.
struct LessonDayControls: View {
    let lesson: LessonMark
    /// Marks the day as a lesson day, or unmarks it.
    let toggleLesson: () -> Void
    /// Saves how hard the day's lesson felt.
    let rateLesson: (PracticeSession.Feeling) -> Void
    /// The journal's focus, which Mark as Lesson Day takes as it equals
    /// the day: a day without practice opened from the calendar, for the
    /// keyboard to mark it. Nil where nothing moves focus here.
    var focus: DayFocus?

    var body: some View {
        if case .marked(let feeling) = lesson {
            // Rated here, on its day, not after practice: a lesson isn't a
            // session, and is often had away from the Mac.
            FeelingChoice(
                question: "How was the lesson?",
                choice: Binding(get: { feeling }, set: { $0.map(rateLesson) }),
                aboutRightMeans: PracticeSession.Feeling.aboutRightLessonMeans)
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

/// Where the journal's keyboard focus goes for a day: `focused` equal to
/// `day`.
struct DayFocus {
    let focused: FocusState<Date?>.Binding
    let day: Date
}

#Preview("A day not marked") {
    VStack(alignment: .leading, spacing: 12) {
        LessonDayControls(lesson: .notMarked, toggleLesson: {}, rateLesson: { _ in })
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

#Preview("A lesson day, rated") {
    VStack(alignment: .leading, spacing: 12) {
        LessonBadge(feeling: .tooEasy)
        LessonDayControls(lesson: .marked(.tooEasy), toggleLesson: {}, rateLesson: { _ in })
    }
    .padding()
    .frame(width: 420, alignment: .leading)
}

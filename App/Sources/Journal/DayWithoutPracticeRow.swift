import Journal
import Quiz
import SwiftUI

/// A day without practice in the journal's list: a lesson day, a day of
/// a Daily Quiz, or a day opened from the calendar to mark it a lesson
/// day (docs/design.md, *Journal*). Open, it offers what a day with
/// practice offers at its foot: how the lesson went, and Mark as Lesson
/// Day or Unmark Lesson Day.
struct DayWithoutPracticeRow: View {
    let date: Date
    /// Whether the day is a lesson day, and how the lesson went.
    let lesson: LessonMark
    /// The day's Daily Quiz, if taken.
    let quiz: QuizScoring.Day?
    /// Marks the day as a lesson day, or unmarks it.
    let toggleLesson: () -> Void
    /// Saves how hard the day's lesson felt.
    let rateLesson: (PracticeSession.Feeling) -> Void
    @Binding var isExpanded: Bool

    var body: some View {
        Disclosure(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                LessonDayControls(
                    lesson: lesson, toggleLesson: toggleLesson, rateLesson: rateLesson)
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(date.formatted(.dateTime.weekday(.wide).month().day()))
                        .fontWeight(.medium)
                    if case .marked(let feeling) = lesson { LessonBadge(feeling: feeling) }
                    Spacer()
                    Text("No practice")
                }
                .alignmentGuide(.firstLineCenter) { $0[VerticalAlignment.center] }
                if let quiz {
                    Label(quiz.journalLine, systemImage: "checklist")
                        .font(.caption)
                }
            }
            // The disclosure triangle centers on its label: on the day's
            // line, as a day with practice has it, not between it and the
            // quiz's line under it.
            .alignmentGuide(VerticalAlignment.center) { $0[.firstLineCenter] }
        }
    }
}

extension QuizScoring.Day {
    /// "Daily Quiz: 8 of 10 right, 260 points, 3 min", as the journal
    /// lists the day's quiz.
    var journalLine: String {
        let minutes = max(1, Int((seconds / 60).rounded()))
        return "Daily Quiz: \(score) of 10 right, \(points) points, \(minutes) min"
    }
}

#if DEBUG
    /// The row for a day five days ago, a lesson day or not as `lesson`
    /// says, with `quiz` if one was taken, open or not as `open` says.
    @MainActor
    private func previewRow(
        _ lesson: LessonMark, quiz: QuizScoring.Day? = nil, open: Bool = true
    ) -> some View {
        let day = Calendar.current.date(byAdding: .day, value: -5, to: .now) ?? .now
        return DayWithoutPracticeRow(
            date: day, lesson: lesson, quiz: quiz, toggleLesson: {}, rateLesson: { _ in },
            isExpanded: .constant(open)
        )
        .padding()
        .frame(width: 632)
    }

    #Preview("Opened from the calendar") {
        previewRow(.notMarked)
    }

    #Preview("A lesson day, rated") {
        previewRow(.marked(.aboutRight))
    }

    #Preview("A lesson day, closed") {
        previewRow(.marked(nil), open: false)
    }

    #Preview("A Daily Quiz, closed") {
        let day = Calendar.current.date(byAdding: .day, value: -5, to: .now) ?? .now
        previewRow(
            .notMarked,
            quiz: QuizScoring.Day(day: day, score: 8, points: 260, seconds: 170), open: false)
    }
#endif

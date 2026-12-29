import Journal
import Quiz
import SwiftUI

/// A day without practice in the journal's list: a lesson day, a day of
/// a Daily Quiz, or a day opened from the calendar to mark it a lesson
/// day (docs/design.md, *Journal*). Open, it offers what a day with
/// practice offers at its foot: how the lesson went and its notes, and
/// Mark as Lesson Day or Unmark Lesson Day.
struct DayWithoutPracticeRow: View {
    let date: Date
    /// Whether the day is a lesson day, how the lesson went, and its note.
    let lesson: LessonMark
    /// The day's Daily Quiz, if taken.
    let quiz: QuizScoring.Day?
    /// Marks the day as a lesson day, or unmarks it.
    let toggleLesson: () -> Void
    /// Saves how hard the day's lesson felt.
    let rateLesson: (PracticeSession.Feeling) -> Void
    /// Keeps the lesson's note, as it's typed.
    let keepNote: (String) -> Void
    @Binding var isExpanded: Bool
    /// The journal's focus, which the row's Mark as Lesson Day takes as
    /// the day opens from the calendar.
    var focus: FocusState<Date?>.Binding?

    var body: some View {
        Disclosure(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                LessonDayControls(
                    lesson: lesson, toggleLesson: toggleLesson, rateLesson: rateLesson,
                    keepNote: keepNote, focus: focus.map { DayFocus(focused: $0, day: date) })
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(date.formatted(.dateTime.weekday(.wide).month().day()))
                        .fontWeight(.medium)
                    if case .marked(let feeling, _) = lesson { LessonBadge(feeling: feeling) }
                    Spacer()
                    // Primary, as body text is: the secondary gray here
                    // measured 3.95:1 on white, under the 4.5:1 body text
                    // needs (App/CLAUDE.md, *Secondary color only for
                    // large text*).
                    Text(standing)
                }
                .alignmentGuide(.firstLineCenter) { $0[VerticalAlignment.center] }
                if let noteLine = lesson.noteLine {
                    Text(noteLine).font(.caption).lineLimit(1)
                }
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

    /// What the day's minutes would say: a lesson day counts as a full
    /// day of practice, as the block and the streak count it
    /// (docs/design.md, *Journal*); any other day had none, today none
    /// yet, as it isn't over.
    private var standing: String {
        if case .marked = lesson { return "Counts as a full day" }
        return Calendar.current.isDateInToday(date) ? "No practice yet" : "No practice"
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
    /// The row for a day `daysAgo` days ago, a lesson day or not as
    /// `lesson` says, with `quiz` if one was taken, open or not as `open`
    /// says.
    @MainActor
    private func previewRow(
        _ lesson: LessonMark, quiz: QuizScoring.Day? = nil, open: Bool = true, daysAgo: Int = 5
    ) -> some View {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
        return DayWithoutPracticeRow(
            date: day, lesson: lesson, quiz: quiz, toggleLesson: {}, rateLesson: { _ in },
            keepNote: { _ in }, isExpanded: .constant(open)
        )
        .padding()
        .frame(width: 632)
    }

    #Preview("Opened from the calendar") {
        previewRow(.notMarked)
    }

    #Preview("Today, opened") {
        previewRow(.notMarked, daysAgo: 0)
    }

    #Preview("A lesson day, rated") {
        previewRow(.marked(.aboutRight))
    }

    #Preview("A lesson day, closed") {
        previewRow(.marked(nil), open: false)
    }

    #Preview("A lesson day with notes, closed") {
        previewRow(.marked(.aboutRight, note: "Chorus at 80 BPM\nIntro riff"), open: false)
    }

    #Preview("A Daily Quiz, closed") {
        let day = Calendar.current.date(byAdding: .day, value: -5, to: .now) ?? .now
        previewRow(
            .notMarked,
            quiz: QuizScoring.Day(day: day, score: 8, points: 260, seconds: 170), open: false)
    }
#endif

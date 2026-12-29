import AppKit
import Journal
import Library
import Practice
import PracticeVocabulary
import Quiz
import SwiftUI

/// The journal: the 12-week block, a month calendar with practice marks, and
/// the days as rows that open to show each session (docs/design.md,
/// *Journal*).
struct JournalView: View {
    @Bindable var model: JournalModel
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    /// Goes to Today to start a session.
    let startSession: () -> Void
    /// The day in the list whose Mark as Lesson Day holds the keyboard's
    /// focus: a day without practice opened from the calendar takes it,
    /// as it was opened to be marked; a lesson day doesn't, as its button
    /// would unmark it.
    @FocusState private var focusedDay: Date?
    /// The window's, for Edit › Undo and Redo of a lesson day.
    @Environment(\.undoManager) private var undoManager
    /// The calendar's place on the page, to scroll back to.
    private static let calendarID = "calendar"

    var body: some View {
        ScrollViewReader { scroller in
            journal(scroller)
                // Once the opened day's row is laid out: a scroll in the
                // turn that inserts it finds nothing to scroll to.
                .onChange(of: model.revealed, initial: true) { _, revealed in
                    guard let revealed else { return }
                    withAnimation { scroller.scrollTo(revealed.day, anchor: .top) }
                    // A practiced day's row has nothing that takes the
                    // focus, nor does a button with Keyboard navigation
                    // off: set to either, the focus would leave the
                    // calendar for nowhere. A lesson day's button is
                    // Unmark, which Space would press: the focus stays.
                    if model.day(revealed.day) == nil, !model.isLessonDay(revealed.day),
                        NSApp.isFullKeyboardAccessEnabled
                    {
                        focusedDay = revealed.day
                    }
                    AccessibilityNotification.Announcement(
                        "\(revealed.day.formatted(.dateTime.weekday(.wide).month(.wide).day())) opened"
                    ).post()
                }
        }
        .navigationTitle("Journal")
        .onAppear { model.undo.open(on: undoManager) }
        .onChange(of: undoManager) { _, undoManager in model.undo.open(on: undoManager) }
        .onDisappear {
            model.forgetOpened()
            model.undo.close()
        }
        .task { model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .replyTakenIn)) { note in
            if note.object as? UUID == model.person?.id { model.refresh() }
        }
        .modifier(AsksBeforeUnmarkingALesson(marks: model.lessonMarks))
        .focusedSceneValue(
            \.lessonToday,
            LessonDayCommand(
                day: Calendar.current.startOfDay(for: .now), isLesson: model.isLessonToday,
                toggle: { model.toggleLesson(.now) }))
    }

    private func journal(_ scroller: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Journal").pageTitleStyle()
                // Before the month is read, the title alone: an empty
                // month would say no practice to someone with a history.
                if model.isRead { month(scroller) }
            }
            .padding(24)
            .frame(maxWidth: 680, alignment: .leading)
        }
    }

    /// The month read: its calendar, the block, and its days.
    @ViewBuilder
    private func month(_ scroller: ScrollViewProxy) -> some View {
        JournalCalendar(model: model) {
            withAnimation { scroller.scrollTo(Self.calendarID) }
        }
        .id(Self.calendarID)
        VStack(alignment: .leading, spacing: 8) {
            Text(blockText).font(.headline)
            if !model.blockWeeks.isEmpty {
                BlockView(
                    weeks: model.blockWeeks, daysToCome: model.blockDaysToCome,
                    scales: model.blockScales,
                    current: model.block?.week, goalDays: model.rules.weeklyDays,
                    inARow: model.rules.cleanToPass, names: names)
            }
        }
        daysHeader
        // A reviewer's word on a stretch of days, above those days.
        ForEach(model.periodComments, id: \.comment.id) {
            PeriodCommentCallout(heading: $0.heading(), text: $0.comment.text)
        }
        // An empty month says what fills it, above a day opened to mark
        // it a lesson day; its Start button stays beside lesson days.
        if model.monthIsEmpty {
            Text("No practice this month yet. Sessions you finish appear here.")
        }
        if model.offersStart { Button("Start Today's Session", action: startSession) }
        ForEach(model.entryDates, id: \.self, content: entry)
    }

    /// The day `date`, opening to its sessions; a day without practice
    /// opens to mark it a lesson day.
    @ViewBuilder
    private func entry(_ date: Date) -> some View {
        if let day = model.day(date) {
            DayRow(
                day: day, names: names,
                lesson: model.lesson(on: day.day),
                comments: model.comments,
                dayComments: model.dayComments[day.day] ?? [],
                help: model.help, sessionDetails: model.details,
                quiz: model.quiz(date),
                toggleLesson: { model.toggleLesson(day.day) },
                rateLesson: { model.rateLesson(day.day, $0) },
                keepNote: { model.keepLessonNote(day.day, $0) },
                isExpanded: isExpanded(day.day)
            )
            .id(date)
        } else {
            DayWithoutPracticeRow(
                date: date,
                lesson: model.lesson(on: date),
                quiz: model.quiz(date),
                toggleLesson: { model.toggleLesson(date) },
                rateLesson: { model.rateLesson(date, $0) },
                keepNote: { model.keepLessonNote(date, $0) },
                isExpanded: isExpanded(date), focus: $focusedDay
            )
            .id(date)
        }
    }

    /// Whether the day `day` is open in the list.
    private func isExpanded(_ day: Date) -> Binding<Bool> {
        Binding(
            get: { model.expanded.contains(day) },
            set: { open in
                if open {
                    model.expanded.insert(day)
                } else {
                    model.close(day)
                }
            })
    }

    private var blockText: String {
        guard let block = model.block else {
            return "Your \(model.rules.blockWeeks)-week block starts with your first session."
        }
        return "Week \(block.week) of \(model.rules.blockWeeks), block \(block.block)"
    }

    private var daysHeader: some View {
        HStack {
            Text("Days").font(.headline)
            Spacer()
            Button("Expand All") { model.expandAll() }
            Button("Collapse All") { model.collapseAll() }
        }
        .disabled(model.entryDates.isEmpty)
    }
}

/// A day that opens to show its sessions.
private struct DayRow: View {
    let day: JournalDay
    /// What each song is called, listed or gone from the library.
    let names: SongNames
    /// Whether the day is a lesson day, and how the lesson went.
    let lesson: LessonMark
    /// Reviewers' comments, by session.
    let comments: [UUID: [ReportComment]]
    /// Reviewers' comments on the day as a whole.
    let dayComments: [ReportComment]
    /// When the coach offered help, by session.
    let help: [UUID: [HelpEpisode]]
    /// How each session ended and what its steps were.
    let sessionDetails: [UUID: SessionDetails]
    /// The day's Daily Quiz, if taken.
    let quiz: QuizScoring.Day?
    /// Marks the day as a lesson day, or unmarks it.
    let toggleLesson: () -> Void
    /// Saves how hard the day's lesson felt.
    let rateLesson: (PracticeSession.Feeling) -> Void
    /// Keeps the lesson's note, as it's typed.
    let keepNote: (String) -> Void
    @Binding var isExpanded: Bool

    var body: some View {
        Disclosure(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(day.sessions) { session in
                    SessionSummary(
                        session: session, songName: songName(session.songID),
                        details: sessionDetails[session.id], stepDetails: stepDetails(of: session))
                    ForEach(Array((help[session.id] ?? []).enumerated()), id: \.offset) { item in
                        Label(item.element.line, systemImage: "lifepreserver")
                    }
                    ForEach(comments[session.id] ?? []) { comment in
                        Label("\(comment.author): \(comment.text)", systemImage: "text.bubble")
                    }
                }
                ForEach(dayComments) { comment in
                    Label(
                        "\(comment.author) on the day: \(comment.text)", systemImage: "text.bubble"
                    )
                }
                LessonDayControls(
                    lesson: lesson, toggleLesson: toggleLesson, rateLesson: rateLesson,
                    keepNote: keepNote)
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(day.day.formatted(.dateTime.weekday(.wide).month().day()))
                        .fontWeight(.medium)
                    if case .marked(let feeling, _) = lesson { LessonBadge(feeling: feeling) }
                    Spacer()
                    Text(summary).monospacedDigit()
                }
                .alignmentGuide(.firstLineCenter) { $0[VerticalAlignment.center] }
                // The day at a glance, without opening it (docs/design.md,
                // *Journal*): how it felt and what was played, and the
                // lesson's homework.
                if let details {
                    Text(details).font(.caption).lineLimit(1)
                }
                if let noteLine = lesson.noteLine {
                    Text(noteLine).font(.caption).lineLimit(1)
                }
                if let quiz {
                    Label(quiz.journalLine, systemImage: "checklist")
                        .font(.caption)
                }
            }
            // The disclosure triangle centers on its label: on the day's
            // line, not between it and the lines under it.
            .alignmentGuide(VerticalAlignment.center) { $0[.firstLineCenter] }
        }
    }

    /// "22 of 30 min planned · 14 clean, 3 misses": practiced against
    /// planned, first, as the habit a novice controls is showing up.
    private var summary: String {
        let time = MinutesAgainstPlan.words(
            practiced: Int((day.practicedSeconds / 60).rounded()),
            planned: day.sessions.map(\.plannedMinutes).reduce(0, +))
        return "\(time) · \(day.cleanReps) clean, \(StepTally.misses(day.missedReps))"
    }

    /// "Song A, Song B · felt about right at 80 BPM": the day's songs,
    /// and how its last rated session felt, at what its rating was of.
    private var details: String? {
        let rated = day.sessions.last { $0.feeling != nil }
        let names = Array(Set(day.sessions.compactMap { songName($0.songID) })).sorted()
        let songs = names.isEmpty ? nil : names.joined(separator: ", ")
        return switch (songs, rated.flatMap(SessionSummary.felt)) {
        case (let songs?, let felt?): "\(songs) · felt \(felt)"
        case (let songs?, nil): songs
        case (nil, let felt?): "Felt \(felt)."
        case (nil, nil): nil
        }
    }

    /// What each of `session`'s steps worked on, in words, by its order,
    /// where that says more than its kind.
    private func stepDetails(of session: PracticeSession) -> [Int: String] {
        Dictionary(
            session.orderedSteps.compactMap { step in
                step.step.detail(
                    song: songName(step.song), section: step.part?.name, itemID: step.itemID
                ).map { (step.order, $0) }
            }, uniquingKeysWith: { first, _ in first })
    }

    private func songName(_ song: SongID?) -> String? {
        song.map { names[$0] }
    }
}

private struct SessionSummary: View {
    let session: PracticeSession
    let songName: String?
    let details: SessionDetails?
    /// What each step worked on, in words, by its order.
    let stepDetails: [Int: String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(heading)
                if let feeling = session.feeling, let felt = Self.felt(session) {
                    FeelingSymbol(feeling: feeling)
                    Text("Felt \(felt).")
                }
            }
            ForEach(session.orderedSteps) { step in
                if step.startedAt != nil {
                    Text(
                        "\(title(of: step)): "
                            + (details?.tallies[step.order]?.line
                                ?? step.kind.lineWithNothingMarked(
                                    in: step.timeTaken, planned: step.plannedSeconds))
                    )
                }
            }
            if !session.note.isEmpty {
                Text("“\(session.note)”").italic()
            }
        }
    }

    /// "too hard at 80 BPM": how `session` felt, at the tempo its song
    /// was last played at, which its rating asked about; nil unrated.
    static func felt(_ session: PracticeSession) -> String? {
        session.feeling.map { feeling in
            feeling.wordInSentence + (session.songTempoBPM.map { " at \($0) BPM" } ?? "")
        }
    }

    private var heading: String {
        let time = session.startedAt.formatted(date: .omitted, time: .shortened)
        let minutes = MinutesAgainstPlan.words(
            practiced: Int(((session.practicedSeconds ?? 0) / 60).rounded()),
            planned: session.plannedMinutes)
        let song = songName.map { " on \($0)" } ?? ""
        let ended =
            switch details?.ending {
            case .stopped: ", stopped early"
            case .interrupted: ", cut short"
            case .finished, nil: ""
            }
        guard session.plannedMinutes > 0 else {
            return "\(time): only tuning planned\(song)\(ended)."
        }
        return "\(time): \(minutes)\(song)\(ended)."
    }

    /// "Scale, F major, position 3": the kind, and what it was when known.
    private func title(of step: SessionStep) -> String {
        let kind = StepKind.title(
            ofKept: step.kind, runThrough: details?.tallies[step.order]?.runThrough)
        guard let detail = stepDetails[step.order] else { return kind }
        return "\(kind), \(detail)"
    }
}

#Preview("A month of practice") {
    JournalView(model: .preview(.practiced()), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

#Preview("A month of practice, dark") {
    JournalView(model: .preview(.practiced()), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
        .preferredColorScheme(.dark)
}

#Preview("A month of practice, a short day") {
    let library = PreviewLibrary.practiced()
    // Five minutes on the 13th day back, a day of no other practice.
    let today = Calendar.current.startOfDay(for: .now)
    let day = Calendar.current.date(byAdding: .day, value: -13, to: today) ?? today
    library.practice(.warmUp, minutes: 5, at: day.addingTimeInterval(18 * 3600))
    return JournalView(model: .preview(library), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

#Preview("Before the month is read") {
    JournalView(model: .unread(.practiced()), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

#Preview("Every day open") {
    JournalView(
        model: .preview(.practiced()) { $0.expandAll() }, names: PreviewLibrary.names,
        startSession: {}
    )
    .frame(width: 760, height: 900)
}

#Preview("A lesson day, rated, open") {
    let model = JournalModel.preview(.practiced()) { model in
        if let day = model.entryDates.first {
            model.rateLesson(day, .aboutRight)
        }
        model.expandAll()
    }
    return JournalView(model: model, names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

#Preview("A day without practice, opened") {
    JournalView(
        model: .preview(.practiced(), setUp: openLastDayWithoutPractice),
        names: PreviewLibrary.names, startSession: {}
    )
    .frame(width: 760, height: 900)
}

/// Opens the last day of `model`'s month before today without practice,
/// as a click on it in the calendar does.
@MainActor
private func openLastDayWithoutPractice(in model: JournalModel) {
    let today = Calendar.current.startOfDay(for: .now)
    let days: [Date] = model.weeks.flatMap { $0.compactMap(\.self) }
    let empty = days.last { day in day < today && model.day(day) == nil }
    if let empty { model.open(empty) }
}

#Preview("A teacher's comment on two weeks") {
    let library = PreviewLibrary.practiced()
    addCommentOnTwoWeeks(to: library)
    return JournalView(model: .preview(library), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

/// A teacher's reply on the last two weeks, taken in with a comment on
/// all those days.
@MainActor
private func addCommentOnTwoWeeks(to library: PreviewLibrary) {
    let journal = library.journal
    guard let person = library.person else { return }
    library.problems.attempt(.notSaved("a preview's comment")) {
        let start = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        try journal.receive(
            ReportComment.Incoming(
                replyItemID: UUID(), author: "Ms. Lee",
                text: "Two steady weeks. Keep the chorus slow until it's clean five times.",
                subject: .period(
                    DateInterval(start: Calendar.current.startOfDay(for: start), end: .now))),
            for: person, sentAt: .now)
    }
}

#Preview("No practice yet") {
    JournalView(model: .preview(.empty()), names: PreviewLibrary.names, startSession: {})
        .frame(width: 760, height: 900)
}

extension VerticalAlignment {
    /// The middle of a label's first line, which a disclosure triangle
    /// lines up with: a day's row, with practice or without.
    private enum FirstLineCenter: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[VerticalAlignment.center]
        }
    }

    static let firstLineCenter = VerticalAlignment(FirstLineCenter.self)
}

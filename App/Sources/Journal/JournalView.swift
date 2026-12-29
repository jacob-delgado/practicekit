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
    /// as it was opened to be marked.
    @FocusState private var focusedDay: Date?

    var body: some View {
        ScrollViewReader { scroller in
            journal
                // Once the opened day's row is laid out: a scroll in the
                // turn that inserts it finds nothing to scroll to.
                .onChange(of: model.revealed, initial: true) { _, revealed in
                    guard let revealed else { return }
                    withAnimation { scroller.scrollTo(revealed.day, anchor: .top) }
                    // A practiced day's row has nothing that takes the
                    // focus: set to it, the focus would leave the calendar
                    // for nowhere.
                    if model.day(revealed.day) == nil { focusedDay = revealed.day }
                    AccessibilityNotification.Announcement(
                        "\(revealed.day.formatted(.dateTime.weekday(.wide).month(.wide).day())) opened"
                    ).post()
                }
        }
        .navigationTitle("Journal")
        .onDisappear { model.forgetOpened() }
        .task { model.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: .replyTakenIn)) { note in
            if note.object as? UUID == model.person?.id { model.refresh() }
        }
        .focusedSceneValue(
            \.lessonToday,
            LessonToday(
                isLesson: model.isLessonToday, toggle: { model.toggleLesson(.now) }
            ))
    }

    private var journal: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Journal").pageTitleStyle()
                // Before the month is read, the title alone: an empty
                // month would say no practice to someone with a history.
                if model.isRead { month }
            }
            .padding(24)
            .frame(maxWidth: 680, alignment: .leading)
        }
    }

    /// The month read: its calendar, the block, and its days.
    @ViewBuilder
    private var month: some View {
        calendar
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
                lesson: model.isLessonDay(day.day)
                    ? .marked(model.lessonFeeling(day.day)) : .notMarked,
                comments: model.comments,
                dayComments: model.dayComments[day.day] ?? [],
                help: model.help, sessionDetails: model.details,
                quiz: model.quiz(date),
                toggleLesson: { model.toggleLesson(day.day) },
                rateLesson: { model.rateLesson(day.day, $0) },
                isExpanded: isExpanded(day.day)
            )
            .id(date)
        } else {
            DayWithoutPracticeRow(
                date: date,
                lesson: model.isLessonDay(date) ? .marked(model.lessonFeeling(date)) : .notMarked,
                quiz: model.quiz(date),
                toggleLesson: { model.toggleLesson(date) },
                rateLesson: { model.rateLesson(date, $0) },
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

    @ViewBuilder
    private func dayCell(_ date: Date?) -> some View {
        if let date {
            DayCell(
                date: date, day: model.day(date), isLesson: model.isLessonDay(date),
                historyBegan: model.historyBegan, quizTaken: model.quiz(date) != nil,
                open: { model.open(date) },
                toggleLesson: { model.toggleLesson(date) })
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 36).accessibilityHidden(true)
        }
    }

    private var calendar: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Previous Month", systemImage: "chevron.left") {
                    model.showMonth(-1)
                }
                .labelStyle(.iconOnly)
                Spacer()
                Text(model.month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button("Next Month", systemImage: "chevron.right") {
                    model.showMonth(1)
                }
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            // Not lazy: a month is at most 42 cells, and a lazy grid drops
            // the weeks scrolled out of view from the accessibility tree, so
            // a day could not be found once the days below were opened.
            Grid(horizontalSpacing: 4, verticalSpacing: 6) {
                GridRow {
                    ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol).font(.caption.bold()).accessibilityHidden(true)
                    }
                }
                ForEach(Array(model.weeks.enumerated()), id: \.offset) { _, week in
                    GridRow {
                        ForEach(Array(week.enumerated()), id: \.offset) { _, date in
                            dayCell(date)
                        }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.month.formatted(.dateTime.month(.wide).year()))
            Text(
                "Click a day, up to today, to open it. Mark a lesson day from an open day, by Control-clicking it, or for today from the Session menu."
            )
            .font(.caption)
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Calendar")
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

/// A calendar day: its number, a mark for a full or short practice day, and
/// a mark for a lesson. Today's number is in a filled circle, as a
/// calendar marks it; a lesson day has a full day's mark, as it counts as
/// one; a day still to come, or before the person's history began, has no
/// practice mark, where an empty ring read as a day missed. Clicking a day, today or before,
/// opens it below, one without practice to mark it a lesson day;
/// Control-clicking marks or unmarks a lesson day.
private struct DayCell: View {
    let date: Date
    let day: JournalDay?
    let isLesson: Bool
    let quizTaken: Bool
    let open: () -> Void
    let toggleLesson: () -> Void
    /// Where the day falls against today, and what its mark says.
    private let onTheCalendar: CalendarDay

    /// How tall a day's marks are, whichever it shows: as tall as the
    /// tallest, a lesson's cap (14 points, where a day's circle alone is
    /// 12.5), so marking a day moves no row under it, nor the caption
    /// below them.
    private static let marksHeight: CGFloat = 14

    init(
        date: Date, day: JournalDay?, isLesson: Bool, historyBegan: Date?, quizTaken: Bool,
        open: @escaping () -> Void, toggleLesson: @escaping () -> Void
    ) {
        self.date = date
        self.day = day
        self.isLesson = isLesson
        self.quizTaken = quizTaken
        self.open = open
        self.toggleLesson = toggleLesson
        onTheCalendar = CalendarDay(
            on: date, practice: day?.kind, isLesson: isLesson, historyBegan: historyBegan,
            at: .now, calendar: .current)
    }

    var body: some View {
        Button {
            if !isToCome { open() }
        } label: {
            VStack(spacing: 2) {
                number
                HStack(spacing: 2) {
                    // Hidden, not left out, so every row keeps its height.
                    Image(systemName: symbol)
                        .foregroundStyle(
                            onTheCalendar.mark == .none
                                ? AnyShapeStyle(.secondary) : AnyShapeStyle(.success)
                        )
                        .opacity(onTheCalendar.mark == .hidden ? 0 : 1)
                    if isLesson {
                        Image(systemName: "graduationcap.fill").foregroundStyle(.purple)
                    }
                    if quizTaken {
                        Image(systemName: "checklist").foregroundStyle(.tint)
                    }
                }
                .font(.caption2)
                .frame(height: Self.marksHeight)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(isToday ? "Today, " : "")\(date.formatted(.dateTime.month(.wide).day())): \(onTheCalendar.meaning)\(quizTaken ? ", daily quiz" : "")"
        )
        .accessibilityHint(hint)
        .contextMenu {
            Button(isLesson ? "Unmark Lesson Day" : "Mark as Lesson Day", action: toggleLesson)
                .disabled(!canChangeLesson)
        }
        .accessibilityActions {
            if canChangeLesson {
                Button(isLesson ? "Unmark Lesson Day" : "Mark as Lesson Day", action: toggleLesson)
            }
        }
    }

    @ViewBuilder private var number: some View {
        let text = Text(date.formatted(.dateTime.day()))
        if isToday {
            text.fontWeight(.bold).foregroundStyle(.white)
                .frame(minWidth: 22, minHeight: 22)
                .background(Circle().fill(Color.accentColor))
        } else {
            text.frame(minHeight: 22)
        }
    }

    private var isToday: Bool { onTheCalendar.when == .today }

    /// Whether the day's lesson can change: a day to come can't be marked
    /// one, as no lesson was had yet, though one marked can be unmarked.
    private var canChangeLesson: Bool { isLesson || !isToCome }

    /// What a click does: opens the day, one without practice to mark it
    /// a lesson day; nothing for a day to come.
    private var hint: String {
        if isToCome { return "" }
        return day == nil ? "Opens the day, to mark it a lesson day" : "Opens the day"
    }

    private var isToCome: Bool { onTheCalendar.when == .toCome }

    private var symbol: String {
        switch onTheCalendar.mark {
        case .full: "circle.fill"
        case .short: "circle.lefthalf.filled"
        case .none, .hidden: "circle"
        }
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
                    lesson: lesson, toggleLesson: toggleLesson, rateLesson: rateLesson)
            }
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(day.day.formatted(.dateTime.weekday(.wide).month().day()))
                        .fontWeight(.medium)
                    if case .marked(let feeling) = lesson { LessonBadge(feeling: feeling) }
                    Spacer()
                    Text(summary).monospacedDigit()
                }
                .alignmentGuide(.firstLineCenter) { $0[VerticalAlignment.center] }
                // The day at a glance, without opening it (docs/design.md,
                // *Journal*): how it felt and what was played.
                if let details {
                    Text(details).font(.caption).lineLimit(1)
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

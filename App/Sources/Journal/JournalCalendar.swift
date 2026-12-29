import Journal
import SwiftUI

/// The journal's month calendar: the month's name between Previous Month
/// and Next Month, and its days, each opening below (docs/design.md,
/// *Journal*).
struct JournalCalendar: View {
    @Bindable var model: JournalModel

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

    var body: some View {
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

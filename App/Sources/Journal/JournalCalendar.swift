import AppKit
import Journal
import SwiftUI

/// The journal's month calendar: the month's name, then Previous Month,
/// Today and Next Month, as Calendar has them, and its days, each opening
/// below (docs/design.md, *Journal*). Its days are one control, as
/// Calendar's month view is: Tab reaches it once, the arrow keys move a
/// day or a week, Page Up and Page Down a month, and Space or Return
/// opens the day the keyboard is on.
struct JournalCalendar: View {
    @Bindable var model: JournalModel
    /// Brings the calendar back into view, as a move made with the page
    /// scrolled to a day opened below would go unseen.
    let bringIntoView: () -> Void
    /// The start of the day the keyboard is on: today until moved, then
    /// the day moved to or clicked.
    @State private var keyboardDay: Date
    /// The keyboard's day, opened with Space or Return before its month
    /// was read: opened as the month shows, so the list has its row.
    @State private var dayToOpen: Date?
    /// Whether the days have the keyboard.
    @FocusState private var hasKeys: Bool
    /// The day VoiceOver is on, which follows the keyboard's day, and
    /// which the keyboard's day follows.
    @AccessibilityFocusState private var spokenDay: Date?

    /// The calendar of `model`'s month, which `bringIntoView` brings back
    /// into view after a move.
    init(model: JournalModel, bringIntoView: @escaping () -> Void) {
        self.model = model
        self.bringIntoView = bringIntoView
        _keyboardDay = State(initialValue: model.calendar.startOfDay(for: .now))
    }

    /// How the keyboard moves through the days, said where the arrows
    /// are: a laptop's keyboard has no Page Up or Page Down of its own.
    private static let keys =
        "The arrow keys move a day or a week, Page Up and Page Down (fn-Up Arrow and fn-Down Arrow) a month, and Return opens the day."

    /// The days' VoiceOver hint: a short phrase, starting with a verb, as
    /// a hint is; the whole sentence is in the help tag.
    private static let keysHint =
        "Moves with the arrow keys; Page Up and Page Down change the month."

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(model.month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                // Joined, as Calendar's "‹ Today ›" is: the bezel says
                // Today is a button, and draws its word in the label
                // color, not the secondary gray a borderless one has.
                ControlGroup {
                    Button("Previous Month", systemImage: "chevron.left") {
                        model.showMonth(-1)
                    }
                    .labelStyle(.iconOnly)
                    Button("Today", action: showToday)
                        .help("Show today in the calendar")
                    Button("Next Month", systemImage: "chevron.right") {
                        model.showMonth(1)
                    }
                    .labelStyle(.iconOnly)
                }
                .fixedSize()
            }
            days
            Text(
                "Click a day, up to today, to open it, or press Tab, then use the arrow keys and Return. Mark a lesson day from an open day, by Control-clicking it, or from the Session menu."
            )
            .font(.caption)
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Calendar")
        .focusedSceneValue(\.calendarToday, CalendarToday(show: showToday))
    }

    /// The month's days under their weekdays: one control the keyboard
    /// moves through, drawing the day it is on as chosen rather than
    /// ringing it (HIG, *Focus and selection*: a highlight in a
    /// collection).
    private var days: some View {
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
        .accessibilityHint(Self.keysHint)
        .help(Self.keys)
        // Reached by Tab with Keyboard navigation off too, as a list is.
        .focusable(interactions: .edit)
        .focused($hasKeys)
        .focusEffectDisabled()
        .onMoveCommand { direction in
            switch direction {
            case .left: move(.previousDay)
            case .right: move(.nextDay)
            case .up: move(.previousWeek)
            case .down: move(.nextWeek)
            @unknown default: break
            }
        }
        .onKeyPress(keys: [.pageUp, .pageDown]) { press in
            move(press.key == .pageUp ? .previousMonth : .nextMonth)
            return .handled
        }
        .onKeyPress(keys: [.space, .return]) { _ in
            openKeyboardDay()
            return .handled
        }
        .onChange(of: model.month) { _, month in monthShown(month) }
        .onChange(of: hasKeys) { _, hasKeys in
            if hasKeys { keepKeyboardDay(in: model.month) }
        }
        .onChange(of: spokenDay) { _, spoken in
            if let spoken { keyboardDay = spoken }
        }
        .focusedValue(\.calendarLessonDay, keyboardDayCommand)
    }

    @ViewBuilder
    private func dayCell(_ date: Date?) -> some View {
        if let date {
            DayCell(
                date: date, day: model.day(date), isLesson: model.isLessonDay(date),
                historyBegan: model.historyBegan, quizTaken: model.quiz(date) != nil,
                isKeyboardDay: hasKeys && date == keyboardDay, calendar: model.calendar,
                open: {
                    keyboardDay = date
                    dayToOpen = nil
                    model.open(date)
                },
                toggleLesson: { model.toggleLesson(date) }
            )
            .accessibilityFocused($spokenDay, equals: date)
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 36).accessibilityHidden(true)
        }
    }

    /// Moves the keyboard's day, showing its month: by date, not by the
    /// month shown, which a read under way may not have changed yet.
    private func move(_ move: CalendarMove) {
        keyboardDay = move.day(from: keyboardDay, in: model.calendar)
        dayToOpen = nil
        model.showMonth(of: keyboardDay)
        spokenDay = keyboardDay
        bringIntoView()
    }

    /// Shows today's month, the keyboard on today, as Calendar's Today
    /// does; the keyboard stays where it was, a note being typed too.
    private func showToday() {
        keyboardDay = model.calendar.startOfDay(for: .now)
        dayToOpen = nil
        model.showMonth(of: keyboardDay)
        if hasKeys { spokenDay = keyboardDay }
        bringIntoView()
    }

    /// Opens the keyboard's day as a click does, once its month shows; a
    /// day still to come doesn't open, and says so with the alert sound,
    /// as a key that can't act does on a Mac.
    private func openKeyboardDay() {
        guard keyboardDay <= model.calendar.startOfDay(for: .now) else {
            NSSound.beep()
            return
        }
        guard isShown(keyboardDay) else {
            dayToOpen = keyboardDay
            return
        }
        model.open(keyboardDay)
    }

    /// Whether `day` is in the month shown, whose read has landed.
    private func isShown(_ day: Date) -> Bool {
        model.calendar.isDate(day, equalTo: model.month, toGranularity: .month)
    }

    /// Follows `month`, the first of the month just shown: keeps the
    /// keyboard's day in it, opens the day asked for before it was read,
    /// and puts VoiceOver on the keyboard's day, whose cell is there now.
    private func monthShown(_ month: Date) {
        keepKeyboardDay(in: month)
        if let day = dayToOpen, isShown(day) {
            dayToOpen = nil
            model.open(day)
        }
        if hasKeys { spokenDay = keyboardDay }
    }

    /// Keeps the keyboard's day in `month`, the first of the month shown:
    /// a month shown by Previous Month or Next Month starts the keyboard
    /// on today in today's month, else on the 1st.
    private func keepKeyboardDay(in month: Date) {
        guard !isShown(keyboardDay) else { return }
        let today = model.calendar.startOfDay(for: .now)
        keyboardDay = isShown(today) ? today : month
    }

    /// Session's Mark as Lesson Day, for the keyboard's day while the
    /// days have the keyboard: the menu-bar twin of a day's Control-click
    /// menu, which reaches any day with Keyboard navigation off.
    private var keyboardDayCommand: LessonDayCommand? {
        guard hasKeys else { return nil }
        let day = keyboardDay
        return LessonDayCommand(
            day: day, isLesson: model.isLessonDay(day), toggle: { model.toggleLesson(day) })
    }
}

/// A calendar day: its number, a mark for a full or short practice day, and
/// a mark for a lesson. Today's number is bold in a ring; a lesson day has
/// a full day's mark, as it counts as one; a day still to come, or before
/// the person's history began, has no practice mark, where an empty ring
/// read as a day missed. Clicking a day, today or before, opens it below,
/// one without practice to mark it a lesson day; Control-clicking marks or
/// unmarks a lesson day.
private struct DayCell: View {
    let date: Date
    let day: JournalDay?
    let isLesson: Bool
    let quizTaken: Bool
    /// Whether the keyboard is on it, with the days having the keyboard:
    /// drawn as the Mac draws a selection, in the accent the person
    /// chose, gray in a window that isn't in front.
    let isKeyboardDay: Bool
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
        isKeyboardDay: Bool, calendar: Calendar, open: @escaping () -> Void,
        toggleLesson: @escaping () -> Void
    ) {
        self.date = date
        self.day = day
        self.isLesson = isLesson
        self.quizTaken = quizTaken
        self.isKeyboardDay = isKeyboardDay
        self.open = open
        self.toggleLesson = toggleLesson
        onTheCalendar = CalendarDay(
            on: date, practice: day?.kind, isLesson: isLesson, historyBegan: historyBegan,
            at: .now, calendar: calendar)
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
                            DayMarkStyle(
                                onTheCalendar.mark == .none
                                    ? AnyShapeStyle(.secondary) : AnyShapeStyle(.success))
                        )
                        .opacity(onTheCalendar.mark == .hidden ? 0 : 1)
                    if isLesson {
                        Image(systemName: "graduationcap.fill")
                            .foregroundStyle(DayMarkStyle(AnyShapeStyle(.purple)))
                    }
                    if quizTaken {
                        // Blue, not the accent: the person picks the
                        // accent, and a yellow one all but vanishes here.
                        Image(systemName: "checklist")
                            .foregroundStyle(DayMarkStyle(AnyShapeStyle(.blue)))
                    }
                }
                .font(.caption2)
                .frame(height: Self.marksHeight)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // One stop for the whole calendar, not one a day, with Keyboard
        // navigation on: the arrows move between the days.
        .focusable(false)
        // Behind the button, not in its label: there the selection takes
        // the button's focus, never had, and is drawn gray as in a
        // window not in front; here it takes the days'.
        .background(selection, in: .rect(cornerRadius: 6))
        // A second cue, outside the label so the selection doesn't turn
        // it white: the fill alone falls under 3:1 against the calendar
        // in Dark with the blue or graphite accent (2.6:1), in Light
        // with yellow (1.9:1), and in a window not in front; the outline
        // holds in all.
        .overlay {
            if isKeyboardDay {
                RoundedRectangle(cornerRadius: 6).strokeBorder(.primary, lineWidth: 1.5)
            }
        }
        .accessibilityAddTraits(isKeyboardDay ? .isSelected : [])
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
            // Ringed in the label color, not filled with the accent: the
            // person picks the accent, and white on a yellow one reads
            // 1.5:1. On the keyboard's day the ring turns with the text.
            text.fontWeight(.bold)
                .frame(minWidth: 22, minHeight: 22)
                .overlay(Circle().strokeBorder(.primary, lineWidth: 1.5))
        } else {
            text.frame(minHeight: 22)
        }
    }

    /// The keyboard's day's highlight: the Mac's selection, whose text
    /// and marks the system turns to read on it, whatever the accent and
    /// whether or not the window is in front; nothing on another day.
    private var selection: AnyShapeStyle {
        isKeyboardDay ? AnyShapeStyle(.selection) : AnyShapeStyle(.clear)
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

/// A day mark's color, or the label color on a selection the system draws
/// emphasized, where a colored mark would sink into the accent: one color
/// there, as a selected row's symbols are, each mark told apart by its
/// shape.
private struct DayMarkStyle: ShapeStyle {
    let color: AnyShapeStyle

    init(_ color: AnyShapeStyle) {
        self.color = color
    }

    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle {
        environment.backgroundProminence == .increased ? AnyShapeStyle(.primary) : color
    }
}

/// Go › Today in the Calendar: shows today's month, the keyboard on
/// today, from the Journal's calendar while it shows.
struct CalendarToday {
    let show: () -> Void
}

extension FocusedValues {
    /// The Journal's calendar, while it shows, for Go › Today in the
    /// Calendar.
    @Entry var calendarToday: CalendarToday?
}

#if DEBUG
    #Preview("A month of practice") {
        JournalCalendar(model: .preview(.practiced())) {}
            .padding()
            .frame(width: 680)
    }

    #Preview("Days, the keyboard on each") {
        VStack(alignment: .leading, spacing: 4) {
            DayCellsPreview(isKeyboardDay: false)
            // Focusable, as the days are, so the keyboard's day is drawn
            // as they draw it with the keyboard: the window's first
            // focus.
            DayCellsPreview(isKeyboardDay: true).focusable(interactions: .edit)
            // As the window draws it once another is in front.
            DayCellsPreview(isKeyboardDay: true)
        }
        .padding()
        .frame(width: 360)
    }

    /// Four days, as the calendar draws them: a lesson day, one with a
    /// quiz, today, and a day to come, each the keyboard's or not.
    private struct DayCellsPreview: View {
        let isKeyboardDay: Bool

        var body: some View {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            let days = [-3, -1, 0, 2].compactMap {
                calendar.date(byAdding: .day, value: $0, to: today)
            }
            HStack(spacing: 4) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, date in
                    DayCell(
                        date: date, day: nil, isLesson: index == 0, historyBegan: nil,
                        quizTaken: index == 1, isKeyboardDay: isKeyboardDay,
                        calendar: calendar, open: {}, toggleLesson: {})
                }
            }
        }
    }
#endif

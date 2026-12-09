import Journal
import Library
import Practice
import SwiftUI

/// Today's "This week": each day full, short, a rest day or still to come,
/// lesson days marked, today ringed, and the practice days against the
/// week's aim beside the heading, with a key to the marks the week shows.
/// Each mark differs by shape as well as color; a day before the first
/// practice is blank.
struct WeekStrip: View {
    let model: TodayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week").font(.headline)
                Text(
                    "\(model.practicedDays.count) of the \(model.rules.weeklyDays) practice days to aim for"
                )
            }
            HStack(spacing: 12) {
                ForEach(model.week, id: \.self) { day in
                    column(for: day)
                }
            }
            WeekKey(today: model.today, kinds: shownKinds, hasLesson: !model.lessonDays.isEmpty)
        }
    }

    /// The kinds of day this week shows, in the key's order.
    private var shownKinds: [DayKind] {
        let shown = Set(model.week.map(dayKind))
        return DayKind.allCases.filter(shown.contains)
    }

    private func column(for day: Date) -> some View {
        let kind = dayKind(day)
        let lesson = model.lessonDays.contains(day)
        let isToday = Calendar.current.isDate(day, inSameDayAs: model.today)
        let name = day.formatted(.dateTime.weekday(.wide))
        let said =
            "\(name)\(isToday ? ", today" : ""): \(kind.description)\(lesson ? ", lesson day" : "")"
        return VStack(spacing: 4) {
            WeekdayLetter(day: day, isToday: isToday)
            // Blank before the first practice, as tall as a mark, so the
            // days stay in line.
            Image(systemName: kind.symbol ?? "circle")
                .foregroundStyle(kind.isPractice ? .green : .secondary)
                .opacity(kind.symbol == nil ? 0 : 1)
                .accessibilityHidden(true)
            Image(systemName: DayKind.lessonSymbol)
                .font(.caption2)
                .foregroundStyle(.purple)
                .opacity(lesson ? 1 : 0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(said)
        .accessibilityAddTraits(.isStaticText)
        .help(said)
    }

    /// What `day` was or will be. A past day with no practice is a rest
    /// day once the person has practiced; before that, it is blank.
    private func dayKind(_ day: Date) -> DayKind {
        if model.fullDays.contains(day) { return .full }
        if model.practicedDays.contains(day) { return .short }
        guard day < model.today else { return .ahead }
        return model.firstPracticeDay.map { day > $0 } == true ? .rest : .beforeStart
    }
}

/// A day of the week: a full or short practice day, a rest day (past,
/// with no practice), one still to come, or one before the first practice.
private enum DayKind: CaseIterable {
    case full, short, rest, ahead, beforeStart

    static let lessonSymbol = "graduationcap.fill"

    /// Its mark; none before the first practice.
    var symbol: String? {
        switch self {
        case .full: "checkmark.circle.fill"
        case .short: "circle.lefthalf.filled"
        case .rest: "moon.zzz"
        case .ahead: "circle"
        case .beforeStart: nil
        }
    }

    var isPractice: Bool { self == .full || self == .short }

    /// What VoiceOver reads for a day of this kind.
    var description: String {
        switch self {
        case .full: "a full practice day"
        case .short: "a short practice day"
        case .rest: "a rest day"
        case .ahead: "not yet"
        case .beforeStart: "before you started"
        }
    }

    /// What the key says the mark means; a blank day needs no key.
    var meaning: String? {
        switch self {
        case .full: "Full day"
        case .short: "Short day"
        case .rest: "Rest day"
        case .ahead: "To come"
        case .beforeStart: nil
        }
    }
}

/// A day's initial, ringed when it is today: a shape, not only a color,
/// as Calendar marks today.
private struct WeekdayLetter: View {
    let day: Date
    let isToday: Bool

    var body: some View {
        Text(day.formatted(.dateTime.weekday(.narrow)))
            .fontWeight(isToday ? .bold : .regular)
            .frame(width: 22, height: 22)
            .overlay {
                if isToday { Circle().strokeBorder(.tint, lineWidth: 2) }
            }
    }
}

/// What the marks the week shows mean, each drawn as it is in the week,
/// on one line where it fits and two where it doesn't; Today always.
/// Under them, what makes a day full, and what a rest day costs the streak
/// (docs/design.md, *The method*), when the week shows those days.
private struct WeekKey: View {
    let today: Date
    /// The kinds of day the week shows, in the key's order.
    let kinds: [DayKind]
    /// Whether the week has a lesson day.
    let hasLesson: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    practiceEntries
                    otherEntries
                }
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 14) { practiceEntries }
                    HStack(spacing: 14) { otherEntries }
                }
            }
            if kinds.contains(where: \.isPractice) {
                Text("A full day is \(JournalDay.fullDayMinutes) minutes or more, or a lesson.")
            }
            if kinds.contains(.rest) {
                Text("One rest day a week keeps your streak.")
            }
        }
        .font(.callout)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Key to the week")
    }

    @ViewBuilder
    private var practiceEntries: some View {
        ForEach(kinds, id: \.self) { kind in
            if let symbol = kind.symbol, let meaning = kind.meaning {
                entry(meaning) {
                    Image(systemName: symbol)
                        .foregroundStyle(kind.isPractice ? .green : .secondary)
                }
            }
        }
    }

    @ViewBuilder
    private var otherEntries: some View {
        if hasLesson {
            entry("Lesson day") {
                Image(systemName: DayKind.lessonSymbol).foregroundStyle(.purple)
            }
        }
        entry("Today") { WeekdayLetter(day: today, isToday: true) }
    }

    private func entry<Mark: View>(_ meaning: String, @ViewBuilder mark: () -> Mark) -> some View {
        HStack(spacing: 4) {
            mark().accessibilityHidden(true)
            Text(meaning)
        }
    }
}

#Preview("Practiced today, a lesson day") {
    let library = PreviewLibrary.practiced()
    practiceToday(in: library)
    return WeekStrip(model: TodayModel.preview(library))
        .frame(width: 592, alignment: .leading)
        .padding()
}

#Preview("A new week, nothing practiced") {
    WeekStrip(model: TodayModel.preview(PreviewLibrary.empty()))
        .frame(width: 592, alignment: .leading)
        .padding()
}

#Preview("Narrow, the key on two lines") {
    WeekStrip(model: TodayModel.preview(PreviewLibrary.practiced()))
        .frame(width: 380, alignment: .leading)
        .padding()
}

#Preview("Practiced today, dark") {
    let library = PreviewLibrary.practiced()
    practiceToday(in: library)
    return WeekStrip(model: TodayModel.preview(library))
        .frame(width: 592, alignment: .leading)
        .padding()
        .preferredColorScheme(.dark)
}

/// A five-minute session today, and today marked a lesson day, so the
/// week shows a practiced day whatever day the preview is drawn on.
@MainActor
private func practiceToday(in library: PreviewLibrary) {
    library.practice(.warmUp, minutes: 5, at: .now.addingTimeInterval(-600))
    guard let journal = library.journal, let person = library.person else { return }
    library.problems.attempt(.notSaved("today's lesson")) {
        try journal.setLessonDay(true, on: .now, for: person)
    }
}

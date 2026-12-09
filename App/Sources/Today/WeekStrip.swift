import Journal
import Library
import Practice
import SwiftUI

/// Today's "This week": each day full, short, a rest day or still to come,
/// lesson days marked, today ringed, and the practice days against the
/// week's aim beside the heading, with a key to the marks. Each mark
/// differs by shape as well as color.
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
            WeekKey(today: model.today)
        }
    }

    private func column(for day: Date) -> some View {
        let kind = dayKind(day)
        let lesson = model.lessonDays.contains(day)
        let isToday = Calendar.current.isDate(day, inSameDayAs: model.today)
        let name = day.formatted(.dateTime.weekday(.wide))
        return VStack(spacing: 4) {
            WeekdayLetter(day: day, isToday: isToday)
            Image(systemName: kind.symbol)
                .foregroundStyle(kind.isPractice ? .green : .secondary)
                .accessibilityHidden(true)
            Image(systemName: DayKind.lessonSymbol)
                .font(.caption2)
                .foregroundStyle(.purple)
                .opacity(lesson ? 1 : 0)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(name)\(isToday ? ", today" : ""): \(kind.description)\(lesson ? ", lesson day" : "")"
        )
        .accessibilityAddTraits(.isStaticText)
    }

    private func dayKind(_ day: Date) -> DayKind {
        if model.fullDays.contains(day) { return .full }
        if model.practicedDays.contains(day) { return .short }
        return day < model.today ? .rest : .ahead
    }
}

/// A day of the week: a full or short practice day, a rest day (past,
/// with no practice), or one still to come.
private enum DayKind: CaseIterable {
    case full, short, rest, ahead

    static let lessonSymbol = "graduationcap.fill"

    var symbol: String {
        switch self {
        case .full: "checkmark.circle.fill"
        case .short: "circle.lefthalf.filled"
        case .rest: "moon.zzz"
        case .ahead: "circle"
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
        }
    }

    /// What the key says the mark means.
    var meaning: String {
        switch self {
        case .full: "Full day"
        case .short: "Short day"
        case .rest: "Rest day"
        case .ahead: "To come"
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

/// What the week's marks mean, each drawn as it is in the week, on one
/// line where it fits and two where it doesn't.
private struct WeekKey: View {
    let today: Date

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
            Text("A full day is \(JournalDay.fullDayMinutes) minutes or more, or a lesson.")
        }
        .font(.callout)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Key to the week")
    }

    @ViewBuilder
    private var practiceEntries: some View {
        ForEach(DayKind.allCases, id: \.self) { kind in
            entry(kind.meaning) {
                Image(systemName: kind.symbol)
                    .foregroundStyle(kind.isPractice ? .green : .secondary)
            }
        }
    }

    @ViewBuilder
    private var otherEntries: some View {
        entry("Lesson day") {
            Image(systemName: DayKind.lessonSymbol).foregroundStyle(.purple)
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

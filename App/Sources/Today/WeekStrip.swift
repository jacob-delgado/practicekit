import Journal
import Library
import Practice
import SwiftUI

/// Today's "This week": each day full, short, a rest day or still to come,
/// lesson days marked, and the practice days against the week's aim.
struct WeekStrip: View {
    let model: TodayModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("This week").font(.headline)
            HStack(spacing: 12) {
                ForEach(model.week, id: \.self) { day in
                    let kind = dayKind(day)
                    let lesson = model.lessonDays.contains(day)
                    VStack(spacing: 4) {
                        Text(day.formatted(.dateTime.weekday(.narrow)))
                        Image(systemName: kind.symbol)
                            .foregroundStyle(kind.isPractice ? .green : .secondary)
                            .accessibilityHidden(true)
                        Image(systemName: "graduationcap.fill")
                            .font(.caption2)
                            .foregroundStyle(.purple)
                            .opacity(lesson ? 1 : 0)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        "\(day.formatted(.dateTime.weekday(.wide))): \(kind.description)\(lesson ? ", lesson day" : "")"
                    )
                    .accessibilityAddTraits(.isStaticText)
                }
            }
            Text("\(model.practicedDays.count) of \(model.rules.weeklyDays) practice days")
        }
    }

    /// A day of the week: a full or short practice day, a rest day (past,
    /// with no practice), or one still to come.
    private enum DayKind {
        case full, short, rest, ahead

        var symbol: String {
            switch self {
            case .full: "checkmark.circle.fill"
            case .short: "circle.lefthalf.filled"
            case .rest: "moon.zzz"
            case .ahead: "circle"
            }
        }

        var isPractice: Bool { self == .full || self == .short }

        var description: String {
            switch self {
            case .full: "a full practice day"
            case .short: "a short practice day"
            case .rest: "a rest day"
            case .ahead: "not yet"
            }
        }
    }

    private func dayKind(_ day: Date) -> DayKind {
        if model.fullDays.contains(day) { return .full }
        if model.practicedDays.contains(day) { return .short }
        return day < model.today ? .rest : .ahead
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

/// A five-minute session today, and today marked a lesson day, so the
/// week shows a practiced day whatever day the preview is drawn on.
@MainActor
private func practiceToday(in library: PreviewLibrary) {
    guard let journal = library.journal, let person = library.person else { return }
    library.problems.attempt(.notSaved("today's practice")) {
        let start = Date.now.addingTimeInterval(-600)
        let session = try journal.startSession(
            for: person, plannedMinutes: 5, songPath: nil,
            steps: [(kind: StepKind.warmUp.rawValue, minutes: 5)], at: start)
        try journal.finish(session, at: start.addingTimeInterval(300), pausedSeconds: 0)
        try journal.setLessonDay(true, on: .now, for: person)
    }
}

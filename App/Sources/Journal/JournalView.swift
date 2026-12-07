import Journal
import Library
import Practice
import Quiz
import SwiftUI

/// The journal: the 12-week block, a month calendar with practice marks, and
/// the days as rows that open to show each session (docs/design.md,
/// *Journal*).
struct JournalView: View {
    @Bindable var model: JournalModel
    let person: Person?
    let songs: [Song]

    var body: some View {
        ScrollViewReader { scroller in
            journal(scroller)
        }
        .navigationTitle("Journal")
        .task(id: person?.id) { model.refresh(for: person) }
    }

    private func journal(_ scroller: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Journal").font(.pageTitle)
                calendar(scroller)
                VStack(alignment: .leading, spacing: 8) {
                    Text(blockText).font(.headline)
                    if !model.blockWeeks.isEmpty {
                        BlockView(weeks: model.blockWeeks, current: model.block?.week)
                    }
                }
                daysHeader
                if model.entryDates.isEmpty {
                    Text("No practice this month yet. Sessions you finish appear here.")
                } else {
                    ForEach(model.entryDates, id: \.self) { date in
                        if let day = model.day(date) {
                            DayRow(
                                day: day, songs: songs,
                                lesson: model.isLessonDay(day.day)
                                    ? .some(model.lessonFeeling(day.day)) : nil,
                                comments: model.comments,
                                dayComments: model.dayComments[day.day] ?? [],
                                help: model.help, sessionDetails: model.details,
                                quiz: model.quiz(date),
                                isExpanded: Binding(
                                    get: { model.expanded.contains(day.day) },
                                    set: { open in
                                        if open {
                                            model.expanded.insert(day.day)
                                        } else {
                                            model.expanded.remove(day.day)
                                        }
                                    })
                            )
                            .id(date)
                        } else if let quiz = model.quiz(date) {
                            QuizDayRow(quiz: quiz).id(date)
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 680, alignment: .leading)
        }
    }

    private var blockText: String {
        guard let block = model.block else {
            return "Your \(model.rules.blockWeeks)-week block starts with your first session."
        }
        return "Week \(block.week) of \(model.rules.blockWeeks), block \(block.block)"
    }

    private func calendar(_ scroller: ScrollViewProxy) -> some View {
        VStack(spacing: 8) {
            HStack {
                Button("Previous Month", systemImage: "chevron.left") {
                    model.showMonth(-1, for: person)
                }
                .labelStyle(.iconOnly)
                Spacer()
                Text(model.month.formatted(.dateTime.month(.wide).year())).font(.headline)
                Spacer()
                Button("Next Month", systemImage: "chevron.right") {
                    model.showMonth(1, for: person)
                }
                .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(Array(model.weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(.caption.bold()).accessibilityHidden(true)
                }
                ForEach(Array(model.grid.enumerated()), id: \.offset) { _, date in
                    if let date {
                        DayCell(
                            date: date, day: model.day(date), isLesson: model.isLessonDay(date),
                            quizTaken: model.quiz(date) != nil,
                            open: {
                                // A day with practice opens, below.
                                model.expanded.insert(date)
                                withAnimation { scroller.scrollTo(date, anchor: .top) }
                            },
                            toggleLesson: { model.toggleLesson(date, for: person) })
                    } else {
                        Color.clear.frame(height: 36).accessibilityHidden(true)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.month.formatted(.dateTime.month(.wide).year()))
            Text("Click a day to open it. Right-click a day to mark it as a lesson day.")
                .font(.caption).foregroundStyle(.secondary)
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
        .disabled(model.days.isEmpty)
    }
}

/// A calendar day: its number, a mark for a full or short practice day, and
/// a mark for a lesson. Clicking it marks or unmarks a lesson day.
private struct DayCell: View {
    let date: Date
    let day: JournalDay?
    let isLesson: Bool
    let quizTaken: Bool
    let open: () -> Void
    let toggleLesson: () -> Void

    var body: some View {
        Button {
            if day != nil || quizTaken { open() }
        } label: {
            VStack(spacing: 2) {
                Text(date.formatted(.dateTime.day()))
                HStack(spacing: 2) {
                    Image(systemName: symbol)
                        .foregroundStyle(
                            day == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.green))
                    if isLesson {
                        Image(systemName: "graduationcap.fill").foregroundStyle(.purple)
                    }
                    if quizTaken {
                        Image(systemName: "checklist").foregroundStyle(.tint)
                    }
                }
                .font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            "\(date.formatted(.dateTime.month(.wide).day())): \(meaning)\(isLesson ? ", lesson day" : "")\(quizTaken ? ", daily quiz" : "")"
        )
        .accessibilityHint(day == nil && !quizTaken ? "" : "Opens the day")
        .contextMenu {
            Button(isLesson ? "Not a Lesson Day" : "Mark as Lesson Day", action: toggleLesson)
        }
        .accessibilityAction(
            named: isLesson ? "Not a Lesson Day" : "Mark as Lesson Day", toggleLesson)
    }

    private var symbol: String {
        switch day?.kind {
        case .full: "circle.fill"
        case .short: "circle.lefthalf.filled"
        case nil: "circle"
        }
    }

    private var meaning: String {
        switch day?.kind {
        case .full: "practiced"
        case .short: "short practice"
        case nil: "no practice"
        }
    }
}

/// A day that opens to show its sessions.
private struct DayRow: View {
    let day: JournalDay
    let songs: [Song]
    /// On a lesson day, how the lesson went (nil inside when not rated);
    /// nil on other days.
    let lesson: PracticeSession.Feeling??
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
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(day.sessions) { session in
                    SessionSummary(
                        session: session, songName: songName(session.songPath),
                        details: sessionDetails[session.id])
                    ForEach(Array((help[session.id] ?? []).enumerated()), id: \.offset) { item in
                        Label(Self.describe(item.element), systemImage: "lifepreserver")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(comments[session.id] ?? []) { comment in
                        Label("\(comment.author): \(comment.text)", systemImage: "text.bubble")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(dayComments) { comment in
                    Label(
                        "\(comment.author) on the day: \(comment.text)", systemImage: "text.bubble"
                    )
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.leading, 8)
            .padding(.top, 6)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(day.day.formatted(.dateTime.weekday(.wide).month().day()))
                        .fontWeight(.medium)
                    if let lesson {
                        Label(
                            lesson.map { "Lesson: \(FaceButton.word($0))" } ?? "Lesson",
                            systemImage: "graduationcap.fill")
                    }
                    Spacer()
                    Text(summary).monospacedDigit()
                }
                // The day at a glance, without opening it (docs/design.md,
                // *Journal*): how it felt and what was played.
                if let details {
                    Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                if let quiz {
                    Label(QuizDayRow.text(quiz), systemImage: "checklist")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    /// "22 of 30 min, 14 clean, 3 missed": practiced against planned.
    private var summary: String {
        let minutes = Int((day.practicedSeconds / 60).rounded())
        let planned = day.sessions.map(\.plannedMinutes).reduce(0, +)
        let time = planned > 0 ? "\(minutes) of \(planned) min" : "\(minutes) min"
        return "\(time), \(day.cleanReps) clean, \(day.missedReps) missed"
    }

    /// "Felt good. Song A, Song B": the day's last rating and its songs.
    private var details: String? {
        let feeling = day.sessions.compactMap(\.feeling).last.map {
            "Felt \(FaceButton.word($0).lowercased())."
        }
        let names = Array(Set(day.sessions.compactMap { songName($0.songPath) })).sorted()
        let parts = [feeling, names.isEmpty ? nil : names.joined(separator: ", ")].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    /// "Help: Three misses in a row. Tried: Slow down 10 BPM."
    private static func describe(_ episode: HelpEpisode) -> String {
        let tried =
            episode.taken.isEmpty
            ? " Nothing tried." : " Tried: \(episode.taken.joined(separator: " "))"
        return "Help: \(episode.reason).\(tried)"
    }

    private func songName(_ path: String?) -> String? {
        songs.first { $0.relativePath == path }?.name ?? path
    }
}

private struct SessionSummary: View {
    let session: PracticeSession
    let songName: String?
    let details: SessionDetails?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                if let feeling = session.feeling {
                    Face(feeling: feeling).frame(width: 18, height: 18)
                    Text(FaceButton.word(feeling))
                }
                Text(heading)
            }
            ForEach(session.orderedSteps) { step in
                let reps = step.orderedReps.filter { !$0.isColdRun }
                if step.startedAt != nil {
                    Text(
                        "\(title(of: step)): "
                            + (reps.isEmpty
                                ? "done"
                                : "\(reps.filter(\.isClean).count) clean, \(reps.filter { !$0.isClean }.count) missed")
                    )
                }
            }
            if !session.note.isEmpty {
                Text("“\(session.note)”").italic()
            }
        }
    }

    private var heading: String {
        let time = session.startedAt.formatted(date: .omitted, time: .shortened)
        let minutes = Int(((session.practicedSeconds ?? 0) / 60).rounded())
        let song = songName.map { " on \($0)" } ?? ""
        let ended =
            switch details?.ending {
            case .stopped: ", stopped early"
            case .interrupted: ", cut short"
            case .finished, nil: ""
            }
        return "\(time): \(minutes) of \(session.plannedMinutes) min planned\(song)\(ended)"
    }

    /// "Scale, F major, position 3": the kind, and what it was when known.
    private func title(of step: SessionStep) -> String {
        let kind = StepKind(rawValue: step.kind)?.title ?? step.kind
        guard let detail = details?.titles[step.order] else { return kind }
        return "\(kind), \(detail)"
    }
}

/// A day with a Daily Quiz but no practice.
private struct QuizDayRow: View {
    let quiz: QuizScoring.Day

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(quiz.day.formatted(.dateTime.weekday(.wide).month().day())).fontWeight(.medium)
            Label(Self.text(quiz), systemImage: "checklist")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.leading, 20)
        .accessibilityElement(children: .combine)
    }

    /// "Daily Quiz: 8 of 10 right, 260 points, 3 min".
    static func text(_ quiz: QuizScoring.Day) -> String {
        let minutes = max(1, Int((quiz.seconds / 60).rounded()))
        return "Daily Quiz: \(quiz.score) of 10 right, \(quiz.points) points, \(minutes) min"
    }
}

#Preview("A month of practice") {
    let library = PreviewLibrary.practiced()
    return JournalView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 760, height: 900)
}

#Preview("A month of practice, dark") {
    let library = PreviewLibrary.practiced()
    return JournalView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 760, height: 900)
    .preferredColorScheme(.dark)
}

#Preview("Every day open") {
    let library = PreviewLibrary.practiced()
    let model = JournalModel.preview(library)
    model.expandAll()
    return JournalView(model: model, person: library.person, songs: PreviewLibrary.songs)
        .frame(width: 760, height: 900)
}

#Preview("No practice yet") {
    let library = PreviewLibrary.empty()
    return JournalView(
        model: .preview(library), person: library.person, songs: PreviewLibrary.songs
    )
    .frame(width: 760, height: 900)
}

import Journal
import Library
import Practice
import SwiftUI

/// The journal: the 12-week block, a month calendar with practice marks, and
/// the days as rows that open to show each session (docs/design.md,
/// *Journal*).
struct JournalView: View {
    @Bindable var model: JournalModel
    let person: Person?
    let songs: [Song]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Journal").font(.largeTitle.bold())
                Text(blockText)
                calendar
                daysHeader
                if model.days.isEmpty {
                    Text("No practice this month yet. Sessions you finish appear here.")
                } else {
                    ForEach(model.days) { day in
                        DayRow(
                            day: day, songs: songs,
                            isExpanded: Binding(
                                get: { model.expanded.contains(day.day) },
                                set: { open in
                                    if open {
                                        model.expanded.insert(day.day)
                                    } else {
                                        model.expanded.remove(day.day)
                                    }
                                }))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 680, alignment: .leading)
        }
        .navigationTitle("Journal")
        .task(id: person?.id) { model.refresh(for: person) }
    }

    private var blockText: String {
        guard let block = model.block else {
            return "Your \(model.rules.blockWeeks)-week block starts with your first session."
        }
        return "Week \(block.week) of \(model.rules.blockWeeks), block \(block.block)"
    }

    private var calendar: some View {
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
                        DayCell(date: date, day: model.day(date))
                    } else {
                        Color.clear.frame(height: 36).accessibilityHidden(true)
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(model.month.formatted(.dateTime.month(.wide).year()))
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

/// A calendar day: its number and a mark for a full or short practice day.
private struct DayCell: View {
    let date: Date
    let day: JournalDay?

    var body: some View {
        VStack(spacing: 2) {
            Text(date.formatted(.dateTime.day()))
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(day == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.green))
        }
        .frame(height: 36)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(date.formatted(.dateTime.month(.wide).day())): \(meaning)")
        .accessibilityAddTraits(.isStaticText)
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
    @Binding var isExpanded: Bool

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(day.sessions) { session in
                    SessionSummary(session: session, songName: songName(session.songPath))
                }
            }
            .padding(.leading, 8)
            .padding(.top, 6)
        } label: {
            HStack {
                Text(day.day.formatted(.dateTime.weekday(.wide).month().day())).fontWeight(.medium)
                Spacer()
                Text(summary).monospacedDigit()
            }
        }
    }

    private var summary: String {
        let minutes = Int((day.practicedSeconds / 60).rounded())
        return "\(minutes) min, \(day.cleanReps) clean, \(day.missedReps) missed"
    }

    private func songName(_ path: String?) -> String? {
        songs.first { $0.relativePath == path }?.name ?? path
    }
}

private struct SessionSummary: View {
    let session: PracticeSession
    let songName: String?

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
                        "\(StepKind(rawValue: step.kind)?.title ?? step.kind): "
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
        return "\(time): \(minutes) of \(session.plannedMinutes) min planned\(song)"
    }
}

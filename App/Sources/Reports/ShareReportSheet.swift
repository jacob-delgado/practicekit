import AppKit
import Journal
import Observation
import Reports
import SwiftUI

/// Whether the window's Share Practice Report sheet is open: one object
/// per window, published to the File menu. (A closure published instead
/// changed on every redraw, so the menu and the window redrew each other
/// without end.)
@MainActor
@Observable
final class ReportSharing {
    var isPresented = false
}

/// File → Share Practice Report…: which days, and which days' notes to keep
/// private, then a .practicekit file to send by AirDrop, Messages or Mail.
struct ShareReportSheet: View {
    enum Range: String, CaseIterable, Identifiable {
        case week = "This Week"
        case sinceLesson = "Since the Last Lesson"
        case month = "30 Days"
        var id: Self { self }
    }

    let journal: Journal
    let person: Person
    @Environment(\.dismiss) private var dismiss
    @State private var range = Range.week
    @State private var privateDays: Set<Date> = []
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share Practice Report")
                .font(.system(.title2, design: .serif, weight: .bold))
            Text(
                "Your sessions, steps and song statuses for these days. Songs go by name; no audio is sent."
            )
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Picker("Days", selection: $range) {
                ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.radioGroup)
            if !daysWithNotes.isEmpty {
                Text("Notes to share").font(.headline)
                ForEach(daysWithNotes, id: \.self) { day in
                    Toggle(
                        day.formatted(.dateTime.weekday(.wide).month().day()),
                        isOn: Binding(
                            get: { !privateDays.contains(day) },
                            set: { share in
                                if share {
                                    privateDays.remove(day)
                                } else {
                                    privateDays.insert(day)
                                }
                            }))
                }
            }
            if let problem { Text(problem).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save Report…") { save() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var interval: DateInterval {
        let calendar = Calendar.current
        let end = Date.now
        let start: Date =
            switch range {
            case .week: calendar.dateInterval(of: .weekOfYear, for: end)?.start ?? end
            case .month: calendar.date(byAdding: .day, value: -30, to: end) ?? end
            case .sinceLesson:
                (try? journal.lessonDays(
                    for: person, in: DateInterval(start: .distantPast, end: end)))?
                    .max() ?? calendar.date(byAdding: .day, value: -7, to: end) ?? end
            }
        return DateInterval(start: start, end: end)
    }

    private var daysWithNotes: [Date] {
        let sessions = (try? journal.sessions(for: person, in: interval)) ?? []
        return Set(
            sessions.filter { !$0.note.isEmpty }.map {
                Calendar.current.startOfDay(for: $0.startedAt)
            }
        )
        .sorted()
    }

    private func save() {
        do {
            let report = try PracticeReport.make(
                from: journal, for: person, in: interval, privateDays: privateDays)
            let panel = NSSavePanel()
            panel.nameFieldStringValue =
                "\(person.name) \(Date.now.formatted(.iso8601.year().month().day())).\(PracticeReport.fileExtension)"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try report.write(to: url)
            dismiss()
        } catch {
            problem = "The report could not be saved. Choose another place and try again."
        }
    }
}

import AppKit
import AudioEngine
import Journal
import Library
import Observation
import Practice
import Reports
import SwiftUI

/// The window's Share Practice Report sheet, and whose report it makes:
/// one object per window, published to the File menu. (A closure published
/// instead changed on every redraw, so the menu and the window redrew each
/// other without end.)
@MainActor
@Observable
final class ReportSharing {
    /// Whose report the open sheet makes, nil while it's closed: whoever
    /// was practicing as it opened. Kept, so a switch made meanwhile in
    /// another window never saves it under someone else's name with this
    /// person's notes, or sends someone else's notes without asking which
    /// to keep private.
    var person: Person?
    /// UI tests only: write this week's report and open it for review,
    /// since a test can't drive the file panel that opens one.
    var reviewsThisWeek = false
    @ObservationIgnored private let people: PeopleModel

    /// The sheet for the people of `people`.
    init(people: PeopleModel) {
        self.people = people
    }

    /// Opens the sheet on the report of whoever is practicing now.
    func open() {
        person = people.current
    }
}

/// File → Share Practice Report…: which days, and which days' notes to keep
/// private, then a .practicekit file to send by AirDrop, Messages or Mail.
struct ShareReportSheet: View {
    enum Range: String, CaseIterable, Identifiable {
        case week = "This Week"
        case sinceLesson = "Since the Last Lesson"
        case month = "30 Days"
        case chosen = "Days I Choose"
        var id: Self { self }
    }

    let journal: Journal
    let person: Person
    /// The library's songs, whose takes can go along.
    var songs: [Song] = []
    /// Finds the songs' takes recorded in some days; a preview hands over
    /// takes instead of reading the songs' folders.
    var findTakes: ([Song], DateInterval) -> [ReportDraft.Take] = ReportDraft.takes(of:in:)
    @Environment(\.dismiss) private var dismiss
    @State private var range = Range.week
    /// The first and last days of a range the person chooses.
    @State private var from = Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now
    @State private var to = Date.now
    @State private var privateDays: Set<Date> = []
    /// Whether the person's takes from these days go along; their own
    /// audio, so a choice they can see.
    @State private var includesRecordings = true
    @State private var problem: String?
    /// The days in range with notes, read when the days chosen change; nil
    /// when they couldn't be read, so nothing is shared until the person
    /// can choose which notes to keep private.
    @State private var daysWithNotes: [DayNotes]? = []
    /// Whether the days chosen hold a session, read with the notes; true
    /// until read, so the sheet doesn't open saying there's nothing.
    @State private var hasSessions = true
    /// The last lesson day, read with the days with notes.
    @State private var lastLesson: Date?
    /// The Share button's view, for the share picker to point at.
    @State private var shareAnchor: NSView?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share Practice Report")
                .font(.system(.title2, design: .serif, weight: .bold))
            Text(
                "Your sessions, steps and song statuses for these days. Songs go by name: the songs' own audio is never sent, only your recordings if you include them."
            )
            .fixedSize(horizontal: false, vertical: true)
            Picker("Days", selection: $range) {
                ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.radioGroup)
            if range == .chosen {
                HStack(spacing: 16) {
                    // The Mac shows a date picker's title beside it without
                    // naming the picker; VoiceOver needs the name on it.
                    DatePicker("From", selection: $from, in: ...to, displayedComponents: .date)
                        .accessibilityLabel("From")
                    DatePicker(
                        "To", selection: $to, in: from...Date.now, displayedComponents: .date
                    )
                    .accessibilityLabel("To")
                }
                .fixedSize()
                .padding(.leading, 20)
            }
            if let daysWithNotes, !daysWithNotes.isEmpty {
                Text("Notes to share").font(.headline)
                ForEach(daysWithNotes, id: \.day) { notes in
                    let day = notes.day
                    // The note's start under its day: by date alone, which
                    // note was which had to be remembered.
                    Toggle(
                        isOn: Binding(
                            get: { !privateDays.contains(day) },
                            set: { share in
                                if share {
                                    privateDays.remove(day)
                                } else {
                                    privateDays.insert(day)
                                }
                            })
                    ) {
                        Text(day.formatted(.dateTime.weekday(.wide).month().day()))
                        // Primary, not the gray a switch gives its
                        // description, which fails the contrast audit.
                        Text(notes.text).lineLimit(2).foregroundStyle(.primary)
                    }
                    .accessibilityLabel(
                        "\(day.formatted(.dateTime.weekday(.wide).month().day())): \(notes.text)")
                }
            }
            let takes = takesInRange
            // A group of its own: under the notes, it read as part of them.
            if !takes.isEmpty {
                Text("Recordings to share").font(.headline)
                Toggle(
                    "Include my recordings (\(takes.count) \(takes.count == 1 ? "take" : "takes"))",
                    isOn: $includesRecordings)
            }
            if daysWithNotes == nil {
                HStack(alignment: .firstTextBaseline) {
                    Text(
                        "Which days have notes couldn't be read from your journal, so the report can't be made yet."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    Button("Try Again") { readDays() }
                }
            }
            if isEmpty {
                Text("No practice or recordings in these days yet, so there's nothing to share.")
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let problem { TintedIconLabel.problem(problem) }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                // AirDrop sends the report's package as it is and Mail zips
                // it; services that can't take a folder aren't offered.
                Button("Share…") { share() }
                    .background(ShareAnchor(view: $shareAnchor))
                    .disabled(daysWithNotes == nil || isEmpty)
                Button("Save Report…") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(daysWithNotes == nil || isEmpty)
            }
        }
        .padding(20)
        .frame(width: 440)
        .task(id: DaysChosen(range: range, from: from, to: to)) { readDays() }
        // Their report goes with them, as their journal does.
        .onReceive(NotificationCenter.default.publisher(for: .personWillBeRemoved)) { note in
            if note.object as? UUID == person.id { dismiss() }
        }
    }

    /// A day's notes, every session's in turn, to choose whether to share.
    private struct DayNotes {
        let day: Date
        let text: String
    }

    /// What the days in the report depend on.
    private struct DaysChosen: Equatable {
        let range: Range
        let from: Date
        let to: Date
    }

    /// Reads the last lesson day and the days in range with notes.
    private func readDays() {
        do {
            let lesson = try journal.lessonDays(
                for: person, in: DateInterval(start: .distantPast, end: .now)
            ).max()
            lastLesson = lesson
            let sessions = try journal.sessions(for: person, in: interval(lastLesson: lesson))
            hasSessions = !sessions.isEmpty
            let byDay = Dictionary(
                grouping: sessions.filter { !$0.note.isEmpty },
                by: { Calendar.current.startOfDay(for: $0.startedAt) })
            daysWithNotes = byDay.keys.sorted().map { day in
                DayNotes(
                    day: day,
                    text: (byDay[day] ?? []).sorted { $0.startedAt < $1.startedAt }.map(\.note)
                        .joined(separator: " "))
            }
        } catch {
            daysWithNotes = nil
        }
    }

    private var interval: DateInterval { interval(lastLesson: lastLesson) }

    /// The days chosen, up to now, from `lastLesson` for Since the Last
    /// Lesson.
    private func interval(lastLesson: Date?) -> DateInterval {
        let days: ReportDays =
            switch range {
            case .week: .thisWeek
            case .sinceLesson: .sinceLesson(lastLesson)
            case .month: .last30Days
            case .chosen: .chosen(first: from, last: to)
            }
        return days.interval(at: .now)
    }

    /// The takes recorded in these days, with their songs.
    /// Nothing to send: no session and no take in the days chosen.
    private var isEmpty: Bool {
        daysWithNotes != nil && !hasSessions && takesInRange.isEmpty
    }

    private var takesInRange: [ReportDraft.Take] {
        findTakes(songs, interval)
    }

    /// The file name a report is saved or shared under.
    private var fileName: String {
        "\(person.name) \(Date.now.formatted(.iso8601.year().month().day())).\(PracticeReport.fileExtension)"
    }

    /// Writes the report to a temporary folder and offers it to AirDrop,
    /// Mail and the other share services.
    private func share() {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "Shared Reports/\(UUID().uuidString)")
        let url = folder.appending(path: fileName)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try ReportDraft(
                journal: journal, person: person, songs: songs, interval: interval,
                privateDays: privateDays, includesRecordings: includesRecordings
            ).write(to: url)
        } catch {
            problem = "The report could not be made. Try again."
            return
        }
        guard let shareAnchor else { return }
        NSSharingServicePicker(items: [url])
            .show(relativeTo: shareAnchor.bounds, of: shareAnchor, preferredEdge: .minY)
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileName
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ReportDraft(
                journal: journal, person: person, songs: songs, interval: interval,
                privateDays: privateDays, includesRecordings: includesRecordings
            ).write(to: url)
            dismiss()
        } catch {
            problem = "The report could not be saved. Choose another place and try again."
        }
    }
}

/// A report to write: whose, which days, which notes kept private, and
/// whether the person's takes go along.
struct ReportDraft {
    /// One take as shared, and its file.
    typealias Take = (recording: PracticeReport.Recording, file: URL)

    let journal: Journal
    let person: Person
    let songs: [Song]
    let interval: DateInterval
    var privateDays: Set<Date> = []
    var includesRecordings = true

    /// Writes the report package at `url`, its takes in `recordings/`.
    @MainActor
    func write(to url: URL) throws {
        var report = try PracticeReport.make(
            from: journal, for: person, in: interval, privateDays: privateDays,
            fullSpeeds: songs.reduce(into: [:]) { speeds, song in
                speeds[song.relativePath] = song.info.fullSpeedBPM
            }, sections: Self.sections(of: songs), cleanInARow: AppSettings.rules.cleanToPass)
        let takes = includesRecordings ? Self.takes(of: songs, in: interval) : []
        report.recordings = takes.map(\.recording)
        try report.write(
            to: url,
            recordings: Dictionary(uniqueKeysWithValues: takes.map { ($0.recording.id, $0.file) }))
    }

    /// The sections each of `songs` has, as Today offers them to work on,
    /// by path: what a reviewer's goal can be on.
    static func sections(of songs: [Song]) -> [String: [PracticeReport.Part]] {
        songs.reduce(into: [:]) { sections, song in
            sections[song.relativePath] = SongSections.peek(from: song.folder).all
                .filter(\.isConfirmed)
                .map { PracticeReport.Part(id: $0.id.uuidString, name: $0.name) }
        }
    }

    /// The takes of `songs` recorded in `interval`, oldest first.
    static func takes(of songs: [Song], in interval: DateInterval) -> [Take] {
        songs.flatMap { song in
            TakeFiles.list(in: song.folder).filter { interval.contains($0.recordedAt) }.map {
                (
                    PracticeReport.Recording(
                        id: $0.id, song: song.name, recordedAt: $0.recordedAt, speed: $0.speed),
                    $0.file
                )
            }
        }
        .sorted { $0.recording.recordedAt < $1.recording.recordedAt }
    }
}

/// Hands back the AppKit view behind a SwiftUI control, so an AppKit
/// popover (the share picker) can point at it.
private struct ShareAnchor: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        let anchor = NSView()
        DispatchQueue.main.async { view = anchor }
        return anchor
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

#Preview("Nothing to share yet") {
    let library = PreviewLibrary.empty()
    return Group {
        if let journal = library.journal, let person = library.person {
            ShareReportSheet(journal: journal, person: person)
        } else {
            LibraryProblemBanner(problems: library.problems)
        }
    }
}

#Preview("A note and takes to share") {
    let library = previewWithNote()
    return Group {
        if let journal = library.journal, let person = library.person {
            ShareReportSheet(
                journal: journal, person: person, songs: PreviewLibrary.songs,
                findTakes: previewTakes(of:in:))
        } else {
            LibraryProblemBanner(problems: library.problems)
        }
    }
}

/// The preview journal with a session from an hour ago that has a note,
/// so the sheet has a day's notes to offer.
@MainActor
private func previewWithNote() -> PreviewLibrary {
    let library = PreviewLibrary.practiced()
    library.practice(
        .song, minutes: 15, on: PreviewLibrary.typicalSong, at: .now.addingTimeInterval(-3_600),
        feeling: .tooEasy, note: "The chorus finally stopped rushing.")
    return library
}

/// Two takes of the first playable song from the last half hour, in
/// `interval`; their files are never read.
private func previewTakes(of songs: [Song], in interval: DateInterval) -> [ReportDraft.Take] {
    guard let song = songs.first(where: \.isPlayable) else { return [] }
    return [600.0, 1_200.0].map { secondsAgo in
        (
            recording: PracticeReport.Recording(
                song: song.name, recordedAt: .now.addingTimeInterval(-secondsAgo), speed: 0.8),
            file: song.folder.appending(path: "takes/\(Int(secondsAgo)).flac")
        )
    }
    .filter { interval.contains($0.recording.recordedAt) }
}

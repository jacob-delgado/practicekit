import AppKit
import AudioEngine
import Journal
import Library
import Observation
import Practice
import PracticeVocabulary
import Reports
import SwiftUI

/// The window's Share Practice Report sheet, and whose report it makes:
/// one object per window, published to the File menu. (A closure published
/// instead changed on every redraw, so the menu and the window redrew each
/// other without end.)
@MainActor
@Observable
final class ReportSharing {
    /// Whose report the open sheet makes, nil while it's closed. A switch
    /// to someone else closes it, so it never saves under someone else's
    /// name with this person's notes, or sends someone else's notes
    /// without asking which to keep private.
    var person: Person?
    /// UI tests only: write this week's report and open it for review,
    /// since a test can't drive the file panel that opens one.
    var reviewsThisWeek = false
    /// UI tests only: open a copy of this week's report for review, as
    /// from another file, the way the file panel opens one.
    var reviewsThisWeekFromACopy = false
    @ObservationIgnored private let practicing: Person?

    /// The sheet for `practicing`'s report, nil while nobody practices.
    init(for practicing: Person?) {
        self.practicing = practicing
    }

    /// Opens the sheet on the report of the person it's for.
    func open() {
        person = practicing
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
    /// The update of their practice history, which a report reads, so the
    /// sheet waits for it.
    let practiceHistory: PracticeHistoryUpdate
    /// The library's songs, whose takes can go along.
    var songs: [Song] = []
    /// Finds the person's takes of the songs recorded in some days; a
    /// preview hands over takes instead of reading the songs' folders.
    var findTakes: ([Song], Person, DateInterval) -> [ReportDraft.Take] =
        ReportDraft.takes(of:recordedBy:in:)
    @Environment(\.dismiss) private var dismiss
    @State private var range = Range.week
    /// The first and last days of a range the person chooses.
    @State private var from = Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now
    @State private var to = Date.now
    @State private var privateDays: Set<Date> = []
    /// Whether the person's takes from these days go along; their own
    /// audio, so a choice they can see.
    @State private var includesRecordings = true
    /// Why the last Share or Save didn't work, until the next starts.
    @State private var problem: String?
    /// The days chosen, and the takes recorded in them, read when they
    /// change.
    @State private var days = DaysRead.reading
    /// The takes listed as the days were read: the ones offered are the
    /// ones sent, whatever is recorded or removed meanwhile.
    @State private var takes: [ReportDraft.Take] = []
    /// The Share button's view, for the share picker to point at.
    @State private var shareAnchor: NSView?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Share Practice Report").sheetTitleStyle()
            if let state = practiceHistory.state {
                PracticeHistoryUpdateView(
                    state: state, triedAgain: practiceHistory.triedAgain,
                    tryAgain: practiceHistory.tryAgain
                )
                .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            } else {
                report
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    /// Which days go in the report and what of them, and its buttons.
    private var report: some View {
        VStack(alignment: .leading, spacing: 14) {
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
            if case .read(let read, _) = days, !read.notes.isEmpty {
                Text("Notes to share").font(.headline)
                NotesToShare(notes: read.notes, privateDays: $privateDays)
            }
            // A group of its own: under the notes, it read as part of them.
            if case .read(_, let takeCount) = days, takeCount > 0 {
                Text("Recordings to share").font(.headline)
                Toggle(
                    "Include my recordings (\(takeCount) \(takeCount == 1 ? "take" : "takes"))",
                    isOn: $includesRecordings)
            }
            if case .unreadable = days {
                HStack(alignment: .firstTextBaseline) {
                    Text(
                        "Which days have notes couldn't be read from your practice history, so the report can't be made yet."
                    )
                    .fixedSize(horizontal: false, vertical: true)
                    Button("Try Again") { readDays() }
                }
            }
            switch days.nothingToSend(includingRecordings: includesRecordings) {
            case .nothingInTheDays?:
                Text("No practice or recordings in these days yet, so there's nothing to share.")
                    .fixedSize(horizontal: false, vertical: true)
            case .takesLeftOut?:
                Text(
                    "There's no practice in these days, only your recordings. Select “Include my recordings” above to share them."
                )
                .fixedSize(horizontal: false, vertical: true)
            case nil:
                EmptyView()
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
                    .disabled(!days.canShare(includingRecordings: includesRecordings))
                Button("Save Report…") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!days.canShare(includingRecordings: includesRecordings))
            }
        }
        .task(id: DaysChosen(range: range, from: from, to: to)) { readDays() }
    }

    /// What the days in the report depend on.
    private struct DaysChosen: Equatable {
        let range: Range
        let from: Date
        let to: Date
    }

    /// Reads the last lesson day, the days in range with notes, and the
    /// songs' takes recorded in them: once each time the days change, where
    /// listing the takes folders on every redraw read the disk on each
    /// click.
    private func readDays() {
        var listed: [ReportDraft.Take] = []
        days = DaysRead.read(reportDays(lastLesson: nil), for: person, from: journal, at: .now) {
            listed = findTakes(songs, person, $0)
            return listed.count
        }
        takes = listed
    }

    /// The days chosen, up to `now`, from the last lesson read for Since
    /// the Last Lesson.
    private func interval(at now: Date) -> DateInterval {
        let lastLesson: Date? = if case .read(let read, _) = days { read.lastLesson } else { nil }
        return reportDays(lastLesson: lastLesson).interval(at: now)
    }

    /// The days chosen, from `lastLesson` for Since the Last Lesson.
    private func reportDays(lastLesson: Date?) -> ReportDays {
        switch range {
        case .week: .thisWeek
        case .sinceLesson: .sinceLesson(lastLesson)
        case .month: .last30Days
        case .chosen: .chosen(first: from, last: to)
        }
    }

    /// The file name a report made at `now` is saved or shared under.
    private func fileName(madeAt now: Date) -> String {
        PracticeReport.fileName(for: person.name, madeAt: now, in: .current)
    }

    /// Writes the report to a temporary folder and offers it to AirDrop,
    /// Mail and the other share services.
    private func share() {
        // Said of this try alone: a share that works says nothing.
        problem = nil
        let now = Date.now
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "Shared Reports/\(UUID().uuidString)")
        let url = folder.appending(path: fileName(madeAt: now))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try ReportDraft(
                journal: journal, person: person, songs: songs, interval: interval(at: now),
                privateDays: privateDays, takes: includesRecordings ? takes : []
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
        problem = nil
        // The name and the days both as of the click: the panel can stay
        // open past midnight, and a report named for one day held the next.
        let now = Date.now
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileName(madeAt: now)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try ReportDraft(
                journal: journal, person: person, songs: songs, interval: interval(at: now),
                privateDays: privateDays, takes: includesRecordings ? takes : []
            ).write(to: url)
            dismiss()
        } catch {
            problem = "The report could not be saved. Choose another place and try again."
        }
    }
}

/// A report to write: whose, which days, which notes kept private, and
/// which takes go along.
struct ReportDraft {
    /// One take as shared, and its file.
    typealias Take = (recording: PracticeReport.Recording, file: URL)

    let journal: Journal
    let person: Person
    let songs: [Song]
    let interval: DateInterval
    var privateDays: Set<Date> = []
    /// The takes that go along, as the person was offered them.
    var takes: [Take] = []

    /// Writes the report package at `url`, its takes in `recordings/`.
    @MainActor
    func write(to url: URL) throws {
        var report = try PracticeReport.make(
            from: journal, for: person, in: interval, privateDays: privateDays,
            cleanInARow: AppSettings.rules.cleanToPass)
        report.recordings = takes.map(\.recording)
        try report.write(
            to: url,
            recordings: Dictionary(uniqueKeysWithValues: takes.map { ($0.recording.id, $0.file) }))
    }

    /// `person`'s takes of `songs` recorded in `interval`, oldest first:
    /// their own alone, as no one else's is theirs to share.
    static func takes(
        of songs: [Song], recordedBy person: Person, in interval: DateInterval
    ) -> [Take] {
        songs.flatMap { song in
            TakeFiles.list(recordedBy: person.id, in: song.folder).filter {
                interval.contains($0.recordedAt)
            }.map {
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

/// Each day's notes, a switch a day to keep them private, as tall as
/// they are up to a few days, then scrolling: a switch a day put the
/// sheet's buttons below a laptop's screen once weeks of notes were
/// chosen.
private struct NotesToShare: View {
    let notes: [DaysToShare.DayNotes]
    @Binding var privateDays: Set<Date>

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(notes, id: \.day) { noted in
                    let dayName = noted.day.formatted(.dateTime.weekday(.wide).month().day())
                    // The note's start under its day: by date alone, which
                    // note was which had to be remembered.
                    Toggle(isOn: isShared(noted.day)) {
                        Text(dayName)
                        // Primary, not the gray a switch gives its
                        // description, which fails the contrast audit.
                        Text(noted.text).lineLimit(2).foregroundStyle(.primary)
                    }
                    .accessibilityLabel("\(dayName): \(noted.text)")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 240)
        // At its notes' height up to the frame's: left to the sheet, the
        // scroll view showed a sliver of the first day.
        .fixedSize(horizontal: false, vertical: true)
        .scrollBounceBehavior(.basedOnSize)
    }

    /// Whether `day`'s notes go in the report: unless kept private.
    private func isShared(_ day: Date) -> Binding<Bool> {
        Binding {
            !privateDays.contains(day)
        } set: { share in
            if share {
                privateDays.remove(day)
            } else {
                privateDays.insert(day)
            }
        }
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
        let journal = library.journal
        if let person = library.person {
            ShareReportSheet(
                journal: journal, person: person,
                practiceHistory: PracticeHistoryUpdate(journal: journal))
        } else {
            LibraryProblemBanner(problems: library.problems)
        }
    }
}

#Preview("A note and takes to share") {
    let library = previewWithNote()
    return Group {
        let journal = library.journal
        if let person = library.person {
            ShareReportSheet(
                journal: journal, person: person,
                practiceHistory: PracticeHistoryUpdate(journal: journal),
                songs: PreviewLibrary.songs, findTakes: previewTakes(of:recordedBy:in:))
        } else {
            LibraryProblemBanner(problems: library.problems)
        }
    }
}

#if DEBUG
    #Preview("Waiting for the practice history's update") {
        let library = PreviewLibrary.practiced()
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    practiceHistory: PracticeHistoryUpdate(journal: journal).previewing(
                        .rebuilding(DerivedFacts.Progress(done: 40, of: 120))))
            } else {
                LibraryProblemBanner(problems: library.problems)
            }
        }
    }

    #Preview("The practice history couldn't update") {
        let library = PreviewLibrary.practiced()
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    practiceHistory: PracticeHistoryUpdate(journal: journal).previewing(.failed))
            } else {
                LibraryProblemBanner(problems: library.problems)
            }
        }
    }
#endif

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
private func previewTakes(
    of songs: [Song], recordedBy _: Person, in interval: DateInterval
) -> [ReportDraft.Take] {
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

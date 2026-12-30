import AppKit
import AudioEngine
import Journal
import Library
import Practice
import PracticeVocabulary
import Reports
import SwiftUI

/// File → Share Practice Report…: which days, and which days' notes to keep
/// private, then a .practicekit file to send by AirDrop, Messages or Mail.
struct ShareReportSheet: View {
    enum Range: String, CaseIterable, Identifiable {
        case last7Days = "Last 7 Days"
        case sinceLesson = "Since the Last Lesson"
        case last30Days = "Last 30 Days"
        case chosen = "Days I Choose"
        var id: Self { self }
    }

    let journal: Journal
    let person: Person
    /// Whose report the window's sheet makes, which says how a write
    /// ended once the sheet is gone.
    let sharing: ReportSharing
    /// The update of their practice history, which a report reads, so the
    /// sheet waits for it.
    let practiceHistory: PracticeHistoryUpdate
    /// The library's songs, whose takes can go along.
    var songs: [Song] = []
    /// Finds the person's takes of the songs recorded in some days, in the
    /// journal; a preview hands over takes instead of reading it.
    var findTakes: @MainActor ([Song], Person, DateInterval, Journal) throws -> [ReportDraft.Take] =
        ReportDraft.takes(of:recordedBy:in:from:)
    @Environment(\.dismiss) private var dismiss
    @State private var range = Range.last7Days
    /// The first and last days of a range the person chooses.
    @State private var from = Calendar.current.date(byAdding: .day, value: -6, to: .now) ?? .now
    @State private var to = Date.now
    @State private var privateDays: Set<Date> = []
    /// Whether the person's takes from these days go along; their own
    /// audio, so a choice they can see.
    @State private var includesRecordings = true
    /// Why the last Share or Save didn't work, until the next starts.
    @State private var problem: String?
    /// The report being written meanwhile, if any.
    @State private var writing = ShareReportButtons.Writing.nothing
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
            // The report written is the one chosen as Share or Save was
            // clicked: a note made private meanwhile would still go.
            choices.disabled(writing != .nothing)
            if let problem { TintedIconLabel.problem(problem) }
            ShareReportButtons(
                writing: writing,
                hasSomethingToSend: days.canShare(includingRecordings: includesRecordings),
                shareAnchor: $shareAnchor
            ) {
                dismiss()
            } share: {
                share()
            } save: {
                save()
            }
        }
        .task(id: DaysChosen(range: range, from: from, to: to)) { readDays() }
    }

    /// Which days, which of their notes and whether the person's takes go
    /// in the report, and what holds it back.
    private var choices: some View {
        VStack(alignment: .leading, spacing: 14) {
            daysChoice
            // Before notes and takes: it says why the first days are bare.
            if case .read(let read, _) = days, let began = read.historyStartSaid {
                Text(began).fixedSize(horizontal: false, vertical: true)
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
        }
    }

    /// The report of the days chosen as of `now`, and what goes along.
    private func draft(at now: Date) -> ReportDraft {
        ReportDraft(
            journal: journal, person: person, songs: songs, interval: interval(at: now),
            privateDays: privateDays, takes: includesRecordings ? takes : [])
    }

    /// What the days in the report depend on.
    private struct DaysChosen: Equatable {
        let range: Range
        let from: Date
        let to: Date
    }

    /// Reads the last lesson day, the days in range with notes, and the
    /// songs' takes recorded in them: once each time the days change, where
    /// looking for the takes' sounds on every redraw read the disk on each
    /// click.
    private func readDays() {
        var listed: [ReportDraft.Take] = []
        days = DaysRead.read(reportDays(lastLesson: nil), for: person, from: journal, at: .now) {
            listed = try findTakes(songs, person, $0, journal)
            return listed.count
        }
        takes = listed
    }

    /// Which days: the choices, the dates of those the person types, and
    /// under them, set in as their caption, the days chosen, which
    /// VoiceOver hears as they change, as it reads only the choice moved
    /// to.
    private var daysChoice: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Days", selection: $range) {
                ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.radioGroup)
            if range == .chosen {
                HStack(spacing: 16) {
                    // The Mac shows a date picker's title beside it without
                    // naming the picker; VoiceOver needs the name on it.
                    // Each bounded by today alone: a day typed past the
                    // other isn't snapped to it, and the days read run
                    // from the earlier to the later (ReportDays.chosen).
                    DatePicker(
                        "From", selection: $from, in: ...Date.now, displayedComponents: .date
                    )
                    .datePickerStyle(.field)
                    .accessibilityLabel("From")
                    DatePicker(
                        "To", selection: $to, in: ...Date.now, displayedComponents: .date
                    )
                    .datePickerStyle(.field)
                    .accessibilityLabel("To")
                }
                .fixedSize()
                .padding(.leading, 20)
            }
            if let span {
                Text(span)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 20)
            }
        }
        .onChange(of: span) { _, span in
            if let span { AccessibilityNotification.Announcement(span).post() }
        }
    }

    /// The days chosen, up to `now`, from the last lesson read for Since
    /// the Last Lesson.
    private func interval(at now: Date) -> DateInterval {
        let lastLesson: Date? = if case .read(let read, _) = days { read.lastLesson } else { nil }
        return reportDays(lastLesson: lastLesson).interval(at: now)
    }

    /// The days chosen, said in dates under the choices ("Dec 21 to
    /// today (7 days)"), as the last 7 days start on another weekday each
    /// day; for Since the Last Lesson, once its lesson is read.
    private var span: String? {
        guard range == .sinceLesson else { return reportDays(lastLesson: nil).span(at: .now) }
        guard case .read(let read, _) = days else { return nil }
        return reportDays(lastLesson: read.lastLesson).span(at: .now)
    }

    /// The days chosen, from `lastLesson` for Since the Last Lesson.
    private func reportDays(lastLesson: Date?) -> ReportDays {
        switch range {
        case .last7Days: .last7Days
        case .sinceLesson: .sinceLesson(lastLesson)
        case .last30Days: .last30Days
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
        let draft = draft(at: now)
        writing = .sharing
        Task {
            defer { writing = .nothing }
            let made: Bool
            do {
                try FileManager.default.createDirectory(
                    at: folder, withIntermediateDirectories: true)
                try await draft.write(to: url)
                made = true
            } catch {
                made = false
            }
            guard sharing.isShowing(person) else {
                sharing.shareDropped(of: person)
                return
            }
            guard made else {
                problem = "The report could not be made. Try again."
                return
            }
            guard let shareAnchor else { return }
            NSSharingServicePicker(items: [url])
                .show(relativeTo: shareAnchor.bounds, of: shareAnchor, preferredEdge: .minY)
        }
    }

    private func save() {
        problem = nil
        // The name and the days both as of the click: the panel can stay
        // open past midnight, and a report named for one day held the next.
        let now = Date.now
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileName(madeAt: now)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let draft = draft(at: now)
        writing = .saving
        Task {
            defer { writing = .nothing }
            do {
                try await draft.write(to: url)
                dismiss()
            } catch let error where !sharing.isShowing(person) {
                sharing.saveFailed(draft, at: url, with: error)
            } catch {
                problem = "The report could not be saved. Choose another place and try again."
            }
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

    /// The report, read from the journal, and its takes' files by
    /// identity.
    @MainActor
    func made() throws -> (report: PracticeReport, recordings: [UUID: URL]) {
        var report = try PracticeReport.make(
            from: journal, for: person, in: interval, privateDays: privateDays,
            cleanInARow: PracticeRules().cleanToPass)
        report.recordings = takes.map(\.recording)
        return (report, Dictionary(uniqueKeysWithValues: takes.map { ($0.recording.id, $0.file) }))
    }

    /// Writes the report package at `url`, its takes in `recordings/`,
    /// copied away from the main actor.
    @MainActor
    func write(to url: URL) async throws {
        let (report, recordings) = try made()
        try await report.writeInBackground(to: url, recordings: recordings)
    }

    /// `person`'s takes of `songs` recorded in `interval`, oldest first,
    /// as `journal` keeps them: their own alone, as no one else's is theirs
    /// to share, and only those whose sound is beside the song to send.
    /// Each names its song as the report's sessions do, with who it's by
    /// and how long it lasts, so two of one title are told apart.
    @MainActor
    static func takes(
        of songs: [Song], recordedBy person: Person, in interval: DateInterval,
        from journal: Journal
    ) throws -> [Take] {
        let byID = Dictionary(songs.map { ($0.id, $0) }) { first, _ in first }
        let songsKept = try PracticeReport.SongLookup(journal)
        return try journal.takes(recordedBy: person, in: interval).compactMap { song, row in
            guard let song = byID[song] else { return nil }
            return (
                recording: PracticeReport.Recording(
                    id: row.id, song: songsKept[song.id],
                    recordedAt: row.recordedAt, speed: row.speed, keyShift: row.pitch.keyShift),
                file: TakeFiles.sound(of: row.id, recordedBy: person.id, in: song.folder)
            )
        }
        .filter { FileManager.default.fileExists(atPath: $0.file.path(percentEncoded: false)) }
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
                        // Primary at body size, not the small gray a
                        // switch gives its description, which fails the
                        // contrast audit.
                        Text(noted.text).lineLimit(2).font(.body).foregroundStyle(.primary)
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

#Preview("Nothing to share yet") {
    let library = PreviewLibrary.empty()
    return Group {
        let journal = library.journal
        if let person = library.person {
            ShareReportSheet(
                journal: journal, person: person,
                sharing: ReportSharing(for: person, problems: library.problems.owned(by: nil)),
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
                sharing: ReportSharing(for: person, problems: library.problems.owned(by: nil)),
                practiceHistory: PracticeHistoryUpdate(journal: journal),
                songs: PreviewLibrary.songs, findTakes: previewTakes(of:recordedBy:in:from:))
        } else {
            LibraryProblemBanner(problems: library.problems)
        }
    }
}

#if DEBUG
    extension ShareReportSheet {
        /// The sheet as a report it began is written, for a preview.
        func previewing(_ writing: ShareReportButtons.Writing) -> Self {
            var sheet = self
            sheet._writing = State(initialValue: writing)
            return sheet
        }

        /// The sheet with `range` chosen, for a preview.
        func previewing(days range: Range) -> Self {
            var sheet = self
            sheet._range = State(initialValue: range)
            return sheet
        }
    }

    #Preview("Days the person chooses, typed in fields") {
        let library = previewWithNote()
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    sharing: ReportSharing(for: person, problems: library.problems.owned(by: nil)),
                    practiceHistory: PracticeHistoryUpdate(journal: journal),
                    songs: PreviewLibrary.songs, findTakes: previewTakes(of:recordedBy:in:from:)
                )
                .previewing(days: .chosen)
            } else {
                LibraryProblemBanner(problems: library.problems)
            }
        }
    }

    #Preview("Since the last lesson, 4 days") {
        let library = previewWithNote()
        if let person = library.person {
            markLesson(daysAgo: 3, for: person, in: library.journal)
        }
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    sharing: ReportSharing(for: person, problems: library.problems.owned(by: nil)),
                    practiceHistory: PracticeHistoryUpdate(journal: journal),
                    songs: PreviewLibrary.songs, findTakes: previewTakes(of:recordedBy:in:from:)
                )
                .previewing(days: .sinceLesson)
            } else {
                LibraryProblemBanner(problems: library.problems)
            }
        }
    }

    #Preview("Preparing the report to share, its choices dimmed") {
        let library = previewWithNote()
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    sharing: ReportSharing(for: person, problems: library.problems.owned(by: nil)),
                    practiceHistory: PracticeHistoryUpdate(journal: journal),
                    songs: PreviewLibrary.songs, findTakes: previewTakes(of:recordedBy:in:from:)
                )
                .previewing(.sharing)
            } else {
                LibraryProblemBanner(problems: library.problems)
            }
        }
    }

    #Preview("Waiting for the practice history's update") {
        let library = PreviewLibrary.practiced()
        return Group {
            let journal = library.journal
            if let person = library.person {
                ShareReportSheet(
                    journal: journal, person: person,
                    sharing: ReportSharing(
                        for: person, problems: library.problems.owned(by: nil)),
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
                    sharing: ReportSharing(
                        for: person, problems: library.problems.owned(by: nil)),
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

/// Marks the day `daysAgo` days before today a lesson day for `person`.
@MainActor
private func markLesson(daysAgo: Int, for person: Person, in journal: Journal) {
    let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) ?? .now
    do {
        try journal.setLessonDay(true, on: day, for: person)
    } catch {
        // Not marked: the preview shows the sheet with no lesson instead.
    }
}

/// Two takes of the first playable song from the last half hour, in
/// `interval`; their files are never read.
private func previewTakes(
    of songs: [Song], recordedBy _: Person, in interval: DateInterval, from _: Journal
) -> [ReportDraft.Take] {
    guard let song = songs.first(where: \.isPlayable) else { return [] }
    return [600.0, 1_200.0].map { secondsAgo in
        (
            recording: PracticeReport.Recording(
                song: .init(id: song.id, name: song.name),
                recordedAt: .now.addingTimeInterval(-secondsAgo), speed: 0.8),
            file: song.folder.appending(path: "takes/\(Int(secondsAgo)).flac")
        )
    }
    .filter { interval.contains($0.recording.recordedAt) }
}

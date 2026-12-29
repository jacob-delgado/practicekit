import AppKit
import Audio
import Journal
import Library
import Practice
import PracticeVocabulary
import Reports
import SwiftUI

/// A report opened for review (docs/design.md, *Reports*): the person's
/// sessions, a comment on any of them, goals to suggest and progress
/// marks, then Send Reply…. Nothing here changes the reviewer's own
/// journal.
struct ReviewView: View {
    /// Who's practicing, as the person menu chose: the reply is from them,
    /// and follows a change made while the window is open.
    let people: PeopleModel
    /// Checks for a newer PracticeKit, which may read a report this one
    /// can't; nil in a build that can't update itself.
    let checkForUpdates: (() -> Void)?
    /// The report as read, and the reply as written to it: a comment on a
    /// moment in a take goes on its day.
    @Bindable var model: ReviewModel
    @State private var takes = ReviewTakes()

    /// The report `model` reads, and the reply it keeps, by the person
    /// practicing.
    init(model: ReviewModel, people: PeopleModel, checkForUpdates: (() -> Void)? = nil) {
        self.model = model
        self.people = people
        self.checkForUpdates = checkForUpdates
    }

    /// The report's file, as it was opened.
    private var url: URL { model.url }

    var body: some View {
        Group {
            switch model.state {
            case .reviewing(let report, _): content(report)
            case .unreadable(let reason):
                UnreadableReport(reason: reason, url: url, checkForUpdates: checkForUpdates)
            case .reading: Color.clear
            }
        }
        .frame(minWidth: 620, minHeight: 520)
        // Joined once read, so Quit lets go of a closed window's reply to
        // the same report, which this one went on from.
        .task {
            model.read()
            QuitSaves.shared.join(model)
        }
        .onAppear { people.join(takes) }
        // The reply is kept as it is written, as a Mac app keeps a draft,
        // so closing asks only about what couldn't be kept.
        .dismissalConfirmationDialog(
            "Close without keeping your reply?", shouldPresent: model.lostOnClosing != nil
        ) {
            Button("Close Anyway", role: .destructive) {}
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(model.lostOnClosing ?? "")
        }
        // A take playing as the window closes stops with it; a change
        // waiting its half second is kept, and one that couldn't be is
        // asked about again at Quit.
        .onDisappear {
            people.leave(takes)
            takes.stop()
            model.keepWhatWaits()
            QuitSaves.shared.closed(model)
        }
    }

    /// Dates as the person lived them, in their time zone: a reviewer
    /// elsewhere would otherwise name another day.
    private var dates: Date.FormatStyle {
        Date.FormatStyle(timeZone: model.report?.calendar.timeZone ?? .current)
    }

    /// The name the reply is signed with: the person practicing, else the
    /// Mac user's first name, as the first profile would be.
    private var reviewer: String { Self.reviewer(in: people) }

    /// The name a reply is signed with while `people` choose who's
    /// practicing: whose reply the window shows.
    static func reviewer(in people: PeopleModel) -> String {
        people.current?.name ?? PeopleModel.firstName()
    }

    /// Whether nobody is practicing because the people couldn't be read:
    /// signed with the Mac user's name instead, and the footer says why.
    private var peopleUnreadable: Bool { people.current == nil }

    private func content(_ report: PracticeReport) -> some View {
        Form {
            header(report)
            tempoTrends(report)
            sessions(report)
            recordings(report)
            AllDaysCommentSection(text: $model.draft.onAllTheDays)
            SuggestedGoalsSection(
                goals: $model.draft.suggestedGoals,
                // The person's own rule: their Today counts the goal's
                // clean runs by it, not the reviewer's.
                songs: GoalSong.all(in: report), cleanInARow: report.cleanInARow)
            marks(report)
            sendSection(report)
        }
        .formStyle(.grouped)
        // On the form, which is always there: its rows are built only as
        // they scroll into sight.
        .focusedSceneValue(\.sendReply, SendReply { send(report) })
        .navigationTitle("Review: \(report.personName)")
        // Its person's practice is its title: the toolbar's would repeat it.
        .toolbar(removing: .title)
    }

    /// Whose practice, who replies, and which days, then those days at a
    /// glance: how much, the cold runs, the chord changes and how it felt.
    /// Who replies shows where writing starts, as a switch of who's
    /// practicing brings the window back to its top.
    private func header(_ report: PracticeReport) -> some View {
        Section {
            Text("\(report.personName)'s practice").paneTitleStyle()
            Text("Replying as \(reviewer)")
            Text(
                "\(report.from.formatted(dates.month(.abbreviated).day().year())) to \(report.lastDay.formatted(dates.month(.abbreviated).day().year())), ^[\(report.sessions.count) session](inflect: true), ^[\(report.lessons.count) lesson](inflect: true)"
            )
            // A history begun within the days: the days before it are
            // empty for that, not for want of practice.
            if let began = report.historyStartSaid { Text(began) }
            ForEach(report.summary(), id: \.self) { Text($0) }
        }
    }

    /// Each song's tempo held for clean runs in a row each day, to see at
    /// a glance whether it is coming up toward full speed.
    @ViewBuilder
    private func tempoTrends(_ report: PracticeReport) -> some View {
        let trends = report.tempoTrends()
        if !trends.isEmpty {
            Section("Tempo Held for \(report.cleanInARow) Clean in a Row, Each Day") {
                ForEach(trends, id: \.song.id) { Text($0.line) }
            }
        }
    }

    private func sessions(_ report: PracticeReport) -> some View {
        Section("Sessions") {
            if report.sessions.isEmpty {
                Text("No sessions in these days.")
            }
            ForEach(report.daysToReview(), id: \.self) { day in
                let sessions = report.sessions(on: day)
                ForEach(sessions) { session in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(report.heading(of: session)).fontWeight(.medium)
                        ForEach(Array(session.namedSteps.enumerated()), id: \.offset) { _, step in
                            Text(
                                step.line(cleanInARow: report.cleanInARow).map {
                                    "\(Self.title(of: step)): \($0)"
                                }
                                    ?? Self.title(of: step))
                        }
                        // What got in the way, and what was tried for it,
                        // as the journal says it.
                        ForEach(Array(session.help.enumerated()), id: \.offset) {
                            Label($0.element.line, systemImage: "lifepreserver")
                        }
                        let takes = report.recordings(of: session)
                        ForEach(takes) { recording in
                            recordingRow(
                                recording, of: report,
                                title:
                                    "Take, \(recording.recordedAt.formatted(dates.hour().minute()))"
                            )
                        }
                        if !session.note.isEmpty {
                            Text("“\(session.note)”")
                        }
                        // A day of one session has the day's field alone,
                        // where two asked the same thing twice.
                        if sessions.count > 1 {
                            CommentEditor(
                                name: "Comment on \(report.heading(of: session))",
                                prompt: "A comment on this session",
                                text: $model.draft[session: session.id])
                        }
                    }
                }
                CommentEditor(
                    name: "Comment on \(report.name(ofDay: day))",
                    prompt: "A comment on the whole day", text: $model.draft[day: day])
            }
        }
    }

    @ViewBuilder
    private func marks(_ report: PracticeReport) -> some View {
        if !report.songs.isEmpty {
            Section("Progress marks") {
                ForEach(report.songs) { song in
                    Picker(report.name(of: song.song), selection: mark(song)) {
                        ForEach(SongProgress.Status.allCases, id: \.self) { status in
                            Text(SongStatusModel.title(status)).tag(status.rawValue)
                        }
                    }
                    .pickerStyle(.radioGroup)
                }
            }
        }
    }

    private func sendSection(_ report: PracticeReport) -> some View {
        Section {
            ReplyCopyNotices(
                name: report.personName, sent: model.sentProblem, written: model.writtenProblem,
                writtenKeeping: model.writtenKeeping, tryAgain: model.retry,
                checkForUpdates: checkForUpdates)
            HStack {
                Text(
                    peopleUnreadable
                        ? "This is \(reviewer)'s reply. The people who practice here couldn't be read. Try Again in the main window's message reads them."
                        : "This is \(reviewer)'s reply. Each person who replies writes their own; choosing someone else in the main window's person menu shows theirs and keeps this one."
                )
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Send Reply…") { send(report) }
            }
        }
    }

    /// "Scale, F major, position 3": the step's kind, and what it worked on.
    private static func title(of step: PracticeReport.Step) -> String {
        let kind =
            StepKind(rawValue: step.kind).map {
                StepKind.title(ofKept: $0, runThrough: step.runThrough)
            } ?? step.kind
        return step.title.map { "\(kind), \($0)" } ?? kind
    }

    private func mark(_ song: PracticeReport.SongStatus) -> Binding<String> {
        Binding {
            model.draft.status(of: song)
        } set: {
            model.draft.mark(song.song, as: $0)
        }
    }
}

/// The reply: what was written and marked, saved where the reviewer
/// chooses.
extension ReviewView {
    private func send(_ report: PracticeReport) {
        guard let url = place(forReplyTo: report) else { return }
        do {
            try model.send(by: reviewer, to: url)
        } catch {
            let alert = NSAlert()
            alert.messageText = Self.replyNotSavedTitle
            alert.informativeText = Self.replyNotSaved(in: url.deletingLastPathComponent())
            alert.addButton(withTitle: Self.chooseAnotherPlace)
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn { send(report) }
        }
    }

    /// Where the reply to `report` goes, chosen in a save panel: nil if
    /// the panel is cancelled. Under a UI test that asks, the first is
    /// a place it can't be saved.
    private func place(forReplyTo report: PracticeReport) -> URL? {
        #if DEBUG
            if let unsaveable = UITestReview.unsaveableReplyPlace() { return unsaveable }
        #endif
        let panel = NSSavePanel()
        panel.nameFieldStringValue = PracticeReport.replyFileName(to: report.personName)
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    /// The title of the alert a reply that couldn't be saved shows.
    static let replyNotSavedTitle = "Couldn't Save the Reply"
    /// What that alert says: the folder it couldn't be saved in, and
    /// that what was written is kept, as a reviewer who wrote a month's
    /// comments fears it lost. Choose Another Place… says what to do.
    static func replyNotSaved(in folder: URL) -> String {
        "The reply couldn't be saved in “\(folder.lastPathComponent)”. What you wrote is kept."
    }
    /// That alert's default button, which asks where again.
    static let chooseAnotherPlace = "Choose Another Place…"
}

/// The takes that came with the report: played, and commented on by moment.
extension ReviewView {
    /// The takes no session claims, each to play; the rest are heard
    /// under their sessions.
    @ViewBuilder
    private func recordings(_ report: PracticeReport) -> some View {
        let loose = report.recordingsOutsideSessions()
        if !loose.isEmpty {
            Section("Recordings") {
                ForEach(loose) { recording in
                    recordingRow(
                        recording, of: report,
                        title:
                            "\(report.name(of: recording.song)), \(recording.recordedAt.formatted(dates.month(.abbreviated).day().year().hour().minute()))"
                    )
                }
            }
        }
    }

    /// A take of `report`, named by `title`, to play, and comment on by
    /// moment while it plays; heard here, never imported.
    @ViewBuilder
    private func recordingRow(
        _ recording: PracticeReport.Recording, of report: PracticeReport, title: String
    ) -> some View {
        HStack {
            Text(title + recording.asPlayed)
            Spacer()
            let isPlaying = takes.playback.sound == recording.id
            Button(
                isPlaying ? "Stop" : "Play", systemImage: isPlaying ? "stop.fill" : "play.fill"
            ) {
                takes.toggle(recording, of: url, sentBy: report.personName)
            }
            .accessibilityLabel(
                "\(isPlaying ? "Stop" : "Play") \(report.name(of: recording.song)) take")
            if isPlaying {
                Button("Comment on This Moment", systemImage: "text.bubble") {
                    commentOnMoment(of: recording, in: report)
                }
            }
        }
        if let unplayable = takes.unplayable, unplayable.take == recording.id {
            switch unplayable.failure {
            case .notRead:
                UnreadTakeNote(sender: report.personName, report: url) {
                    takes.toggle(recording, of: url, sentBy: report.personName)
                }
            case .notStarted:
                SoundNotStartedNote(pressAgain: "Play")
            }
        }
    }

    /// Starts a comment on where the take is playing, on its day in
    /// `report`: "At 0:42 in the Song A take: ".
    private func commentOnMoment(
        of recording: PracticeReport.Recording, in report: PracticeReport
    ) {
        let day = report.day(of: recording)
        let seconds = Int(max(takes.currentTime, 0))
        let at = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        let moment = "At \(at) in the \(report.name(of: recording.song)) take: "
        let earlier = model.draft[day: day]
        model.draft[day: day] = earlier.isEmpty ? moment : earlier + "\n" + moment
    }
}

/// Why a report couldn't be read, and what to do about it.
private struct UnreadableReport: View {
    let reason: ReviewModel.Unreadable
    let url: URL
    let checkForUpdates: (() -> Void)?

    var body: some View {
        switch reason {
        case .notUnderstood:
            EmptyStateView(
                title: "Can't Read This Report", symbol: "doc.questionmark",
                message: "It may have been made by a newer PracticeKit: update to open it.",
                actions: checkForUpdates.map {
                    [.init(title: "Check for Updates…", shortcut: .defaultAction, perform: $0)]
                } ?? [])
        case .notOpened:
            EmptyStateView(
                title: "Can't Open This Report", symbol: "doc.questionmark",
                message:
                    "Part of it is missing, or PracticeKit isn't allowed to open it. Look at it in Finder, or ask for the report again.",
                actions: [
                    .init(title: "Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([url])
                    }
                ])
        case .otherVersion(let otherVersion):
            EmptyStateView(
                title: "Can't Read This Report", symbol: "doc.questionmark",
                message: otherVersion.sentence(canCheckForUpdates: checkForUpdates != nil),
                actions: actions(for: otherVersion))
        }
    }

    /// Check for Updates… for a newer version's report, where the app has
    /// it, pressed by Return as the page's only way on; nothing for an
    /// older one's, which its person shares again.
    private func actions(for otherVersion: PracticeReport.OtherVersion) -> [EmptyStateView.Action] {
        guard case .newer = otherVersion, let checkForUpdates else { return [] }
        return [
            .init(title: "Check for Updates…", shortcut: .defaultAction, perform: checkForUpdates)
        ]
    }
}

#Preview("A month of practice, with takes") {
    let report = previewReport(.practiced(), takes: 2)
    return previewReview(
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

#Preview("A month of practice, dark") {
    let report = previewReport(.practiced(), takes: 2)
    return previewReview(
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
    .preferredColorScheme(.dark)
}

#Preview("No sessions in these days, Sam added three days ago") {
    let report = previewReport(.empty(), historyDaysAgo: 3)
    return previewReview(
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

#Preview("A report this version can't read") {
    previewReview(
        readReport: { _ in
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "A newer report's field"))
        },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

#Preview("A report from an older version") {
    previewReview(
        readReport: { _ in throw PracticeReport.OtherVersion.older(personName: "Sam") },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

#Preview("A report from a newer version") {
    previewReview(
        readReport: { _ in throw PracticeReport.OtherVersion.newer(.report) },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

#Preview("A report from a newer version, in a build that can't update") {
    previewReview(
        readReport: { _ in throw PracticeReport.OtherVersion.newer(.report) }
    )
    .frame(width: 680, height: 800)
}

#Preview("A report whose file is missing") {
    previewReview(
        readReport: { _ in throw CocoaError(.fileReadNoSuchFile) },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

#if DEBUG
    #Preview("A reply that couldn't be saved") {
        AlertWords(
            title: ReviewView.replyNotSavedTitle,
            message: ReviewView.replyNotSaved(in: URL(filePath: "/Volumes/Studio/Shared")),
            buttons: [ReviewView.chooseAnotherPlace, "Cancel"])
    }
#endif

/// The review window on a preview's report, read by `readReport`, Ms.
/// Lee reviewing; it keeps no replies.
@MainActor
private func previewReview(
    readReport: @escaping (URL) throws -> PracticeReport, checkForUpdates: (() -> Void)? = nil
) -> ReviewView {
    ReviewView(
        model: ReviewModel(url: previewReportURL, readReport: readReport, drafts: nil),
        people: .preview(["Ms. Lee"], role: .teacher), checkForUpdates: checkForUpdates)
}

/// Where a preview's report would be; nothing is read there.
let previewReportURL = URL(
    filePath: "/Previews/Sam.practicekit", directoryHint: .isDirectory)

/// A report on `library`'s last 30 days with `takes` of its songs' takes
/// along, made in memory as Share Practice Report makes one, of a history
/// begun `historyDaysAgo`. Its last session took help.
@MainActor
func previewReport(
    _ library: PreviewLibrary, takes: Int = 0, historyDaysAgo: Int = 30
) -> Result<PracticeReport, any Error> {
    Result {
        let journal = library.journal
        guard let person = library.person else {
            throw CocoaError(.fileReadUnknown)
        }
        let end = Date.now
        let start = Calendar.current.date(byAdding: .day, value: -30, to: end) ?? end
        let sessions = try journal.sessions(for: person, in: DateInterval(start: start, end: end))
        if let last = sessions.max(by: { $0.startedAt < $1.startedAt }) {
            let helped = last.startedAt.addingTimeInterval(600)
            try journal.recordHelpShown(.missesInARow, in: last, at: helped)
            try journal.recordHelpTaken(
                .slowDownBy, slowDownShare: 0.1, in: last, at: helped.addingTimeInterval(10))
        }
        var report = try PracticeReport.make(
            from: journal, for: person, in: DateInterval(start: start, end: end))
        // The preview's person is added as it opens, after its sessions.
        report.historyBeganOn = Calendar.current.startOfDay(
            for: Calendar.current.date(byAdding: .day, value: -historyDaysAgo, to: end) ?? end)
        let songs = PreviewLibrary.playableSongs.prefix(takes)
        let songsKept = try PracticeReport.SongLookup(journal)
        report.recordings = songs.enumerated().map { index, song in
            PracticeReport.Recording(
                song: songsKept[song.id],
                recordedAt: end.addingTimeInterval(-Double(index + 1) * 86_400),
                speed: index == 0 ? 0.8 : 1)
        }
        return report
    }
}

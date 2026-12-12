import AppKit
import Audio
import Journal
import Library
import Practice
import Reports
import SwiftUI

/// A report opened for review (docs/design.md, *Reports*): the person's
/// sessions, a comment on any of them, goals to suggest and progress
/// marks, then Send Reply…. Nothing here changes the reviewer's own
/// journal.
struct ReviewView: View {
    let url: URL
    /// Who's practicing, as the person menu chose: the reply is from them,
    /// and follows a change made while the window is open.
    let people: PeopleModel
    /// Reads the report at `url`; a preview hands over one made in memory.
    var readReport: (URL) throws -> PracticeReport = PracticeReport.read(from:)
    /// Checks for a newer PracticeKit, which may read a report this one
    /// can't; nil in a build that can't update itself.
    var checkForUpdates: (() -> Void)?
    /// Where each report's reply is kept once sent, so opened again it
    /// goes on from it; nil in a preview, which keeps none.
    var drafts: ReplyDrafts?
    @State private var report: PracticeReport?
    /// The reply as written: comments, goals and marks, each keeping its
    /// identity however often it is sent; a comment on a moment in a take
    /// goes on its day.
    @State private var draft = ReplyDraft()
    @State private var player = SoundFilePlayer()
    /// The take playing, until it is stopped or plays to its end.
    @State private var playback = SoundPlayback<UUID>.stopped
    /// The take that didn't play when Play was pressed, and why.
    @State private var unplayable: (take: UUID, failure: SoundFilePlayer.Failure)?
    /// Why the report couldn't be read, once reading it failed.
    @State private var unread: UnreadableReport.Reason?
    /// The reply kept from an earlier send that couldn't be read, or the
    /// one just sent that couldn't be kept.
    @State private var draftProblem: DraftProblem?

    var body: some View {
        Group {
            if let report {
                content(report)
            } else if let unread {
                UnreadableReport(reason: unread, url: url, checkForUpdates: checkForUpdates)
            } else {
                // Until the report is read: the window keeps its size.
                Color.clear
            }
        }
        .frame(minWidth: 620, minHeight: 520)
        .task {
            do {
                report = try readReport(url)
            } catch {
                // With no report, the window says why and what to do.
                report = nil
                unread = error is DecodingError ? .notUnderstood : .notOpened
            }
            if let report { readDraft(of: report) }
        }
        // A take playing as the window closes stops with it.
        .onDisappear { player.stop() }
    }

    /// Dates as the person lived them, in their time zone: a reviewer
    /// elsewhere would otherwise name another day.
    private var dates: Date.FormatStyle {
        Date.FormatStyle(timeZone: report?.calendar.timeZone ?? .current)
    }

    /// The name the reply is signed with: the person practicing, else the
    /// Mac user's first name, as the first profile would be.
    private var reviewer: String {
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
            AllDaysCommentSection(text: $draft.onAllTheDays)
            SuggestedGoalsSection(
                goals: $draft.suggestedGoals,
                // The person's own rule: their Today counts the goal's
                // clean runs by it, not the reviewer's.
                songs: GoalSong.all(in: report), cleanInARow: report.cleanInARow)
            marks(report)
            sendSection(report)
        }
        .formStyle(.grouped)
        .navigationTitle("Review: \(report.personName)")
    }

    /// Whose practice and which days, then those days at a glance: how
    /// much, the cold runs, the chord changes and how it felt.
    private func header(_ report: PracticeReport) -> some View {
        Section {
            Text("\(report.personName)'s practice").font(
                .system(.title, design: .serif, weight: .bold))
            Text(
                "\(report.from.formatted(dates.month(.abbreviated).day().year())) to \(report.lastDay.formatted(dates.month(.abbreviated).day().year())), ^[\(report.sessions.count) session](inflect: true), ^[\(report.lessons.count) lesson](inflect: true)"
            )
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
                ForEach(trends, id: \.song) { Text($0.line) }
            }
        }
    }

    private func sessions(_ report: PracticeReport) -> some View {
        Section("Sessions") {
            if report.sessions.isEmpty {
                Text("No sessions in these days.")
            }
            ForEach(Self.days(of: report), id: \.self) { day in
                let sessions = sessions(of: report, on: day)
                ForEach(sessions) { session in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(heading(session)).fontWeight(.medium)
                        ForEach(Array(session.namedSteps.enumerated()), id: \.offset) { _, step in
                            Text(
                                step.line(cleanInARow: report.cleanInARow).map {
                                    "\(Self.title(of: step)): \($0)"
                                }
                                    ?? Self.title(of: step))
                        }
                        // What got in the way, and what was tried for it,
                        // as the journal says it.
                        ForEach(Array((session.help ?? []).enumerated()), id: \.offset) {
                            Label($0.element.line, systemImage: "lifepreserver")
                        }
                        let takes = report.recordings(of: session, calendar: report.calendar)
                        ForEach(takes) { recording in
                            recordingRow(
                                recording,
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
                            TextField(
                                "Comment", text: $draft[session: session.id],
                                prompt: Text("A comment on this session"),
                                axis: .vertical
                            )
                            // A grouped form shows no title for these, so
                            // name them for VoiceOver
                            .accessibilityLabel("Comment on \(heading(session))")
                        }
                    }
                }
                TextField(
                    "Comment on \(day.formatted(dates.weekday(.wide).month().day()))",
                    text: $draft[day: day], prompt: Text("A comment on the whole day"),
                    axis: .vertical
                )
                .accessibilityLabel(
                    "Comment on \(day.formatted(dates.weekday(.wide).month().day()))")
            }
        }
    }

    @ViewBuilder
    private func marks(_ report: PracticeReport) -> some View {
        if !report.songs.isEmpty {
            Section("Progress marks") {
                ForEach(report.songs) { song in
                    Picker(song.song, selection: mark(song)) {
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
            HStack {
                Text(
                    peopleUnreadable
                        ? "Signed as \(reviewer). The people who practice here couldn't be read."
                        : "Signed as \(reviewer). To sign as someone else, choose them in the main window's person menu."
                )
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Send Reply…") { send(report) }
                    .keyboardShortcut(.defaultAction)
            }
            if let draftProblem {
                HStack(alignment: .firstTextBaseline) {
                    TintedIconLabel.problem(draftProblem.sentence)
                    Spacer()
                    Button("Try Again") { retry(draftProblem, of: report) }
                }
            }
        }
    }

    /// "Monday, December 7: 22 of 30 min, Basket Case (full speed 92
    /// BPM), stopped early, felt about right".
    private func heading(_ session: PracticeReport.Session) -> String {
        let ended =
            switch session.ending {
            case .stopped: ", stopped early"
            case .interrupted: ", cut short"
            case .finished, nil: ""
            }
        let song = session.song.map { name in
            ", \(name)" + (session.fullSpeedBPM.map { " (full speed \($0) BPM)" } ?? "")
        }
        let felt = session.feeling.flatMap(PracticeSession.Feeling.init).map {
            ", felt \($0.wordInSentence)"
        }
        return
            "\(session.startedAt.formatted(dates.weekday(.wide).month().day())): \(session.practicedMinutes) of \(session.plannedMinutes) min\(song ?? "")\(ended)\(felt ?? "")"
    }

    /// "Scale, F major, position 3": the step's kind, and what it worked on.
    private static func title(of step: PracticeReport.Step) -> String {
        let kind = StepKind.title(ofKept: step.kind, runThrough: step.runThrough)
        return step.title.map { "\(kind), \($0)" } ?? kind
    }

    private func sessions(
        of report: PracticeReport, on day: Date
    ) -> [PracticeReport.Session] {
        report.sessions.filter { report.calendar.isDate($0.startedAt, inSameDayAs: day) }
    }

    /// The days with a session or a take, oldest first.
    private static func days(of report: PracticeReport) -> [Date] {
        let calendar = report.calendar
        return Set(
            report.sessions.map { calendar.startOfDay(for: $0.startedAt) }
                + report.recordings.map { calendar.startOfDay(for: $0.recordedAt) }
        )
        .sorted()
    }

    private func mark(_ song: PracticeReport.SongStatus) -> Binding<String> {
        Binding {
            draft.status(of: song)
        } set: {
            draft.mark(song.song, as: $0)
        }
    }
}

/// The reply: what was written and marked, gathered and saved.
extension ReviewView {
    private func send(_ report: PracticeReport) {
        let reply = draft.reply(to: report, by: reviewer)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Reply to \(report.personName).\(PracticeReport.fileExtension)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try reply.write(to: url)
        } catch {
            let alert = NSAlert()
            alert.messageText = "Couldn't Save the Reply"
            alert.informativeText =
                "The reply couldn't be saved there. Choose another place and try again."
            alert.runModal()
            return
        }
        keepDraft(of: report)
    }

    /// What went wrong keeping the reply as sent.
    private enum DraftProblem {
        /// The reply sent before couldn't be read: a comment sent again
        /// would come in twice.
        case notRead
        /// The reply just sent couldn't be kept for the report opened again.
        case notKept

        var sentence: String {
            switch self {
            case .notRead:
                "The reply you sent before couldn't be read, so what you send again may arrive twice."
            case .notKept:
                "Your reply was saved, but it couldn't be kept here to go on with when you open this report again."
            }
        }
    }

    /// Goes on from the reply to `report` sent before, if one was.
    private func readDraft(of report: PracticeReport) {
        guard let drafts else { return }
        do {
            draft = try drafts.draft(for: report)
            draftProblem = nil
        } catch {
            draftProblem = .notRead
        }
    }

    /// Keeps the reply as sent, to go on from when `report` opens again.
    private func keepDraft(of report: PracticeReport) {
        guard let drafts else { return }
        do {
            try drafts.keep(draft, for: report)
            draftProblem = nil
        } catch {
            draftProblem = .notKept
        }
    }

    private func retry(_ problem: DraftProblem, of report: PracticeReport) {
        switch problem {
        case .notRead: readDraft(of: report)
        case .notKept: keepDraft(of: report)
        }
    }
}

/// The takes that came with the report: played, and commented on by moment.
extension ReviewView {
    /// The takes no session claims, each to play; the rest are heard
    /// under their sessions.
    @ViewBuilder
    private func recordings(_ report: PracticeReport) -> some View {
        let loose = report.recordingsOutsideSessions(calendar: report.calendar)
        if !loose.isEmpty {
            Section("Recordings") {
                ForEach(loose) { recording in
                    recordingRow(
                        recording,
                        title:
                            "\(recording.song), \(recording.recordedAt.formatted(dates.month(.abbreviated).day().year().hour().minute()))"
                    )
                }
            }
        }
    }

    /// A take, named by `title`, to play, and comment on by moment while
    /// it plays; heard here, never imported.
    @ViewBuilder
    private func recordingRow(_ recording: PracticeReport.Recording, title: String) -> some View {
        HStack {
            Text(
                title
                    + (recording.speed == 1
                        ? ""
                        : " at "
                            + recording.speed.formatted(
                                .percent.precision(.fractionLength(0)))))
            Spacer()
            let isPlaying = playback.sound == recording.id
            Button(
                isPlaying ? "Stop" : "Play", systemImage: isPlaying ? "stop.fill" : "play.fill"
            ) {
                toggle(recording)
            }
            .accessibilityLabel("\(isPlaying ? "Stop" : "Play") \(recording.song) take")
            if isPlaying {
                Button("Comment on This Moment", systemImage: "text.bubble") {
                    commentOnMoment(of: recording)
                }
            }
        }
        if let unplayable, unplayable.take == recording.id {
            switch unplayable.failure {
            case .notRead:
                TintedIconLabel.problem("This take's sound couldn't be read from the report.")
            case .notStarted:
                SoundNotStartedNote(pressAgain: "Play")
            }
        }
    }

    /// Starts a comment on where the take is playing, on the take's day:
    /// "At 0:42 in the Song A take: ".
    private func commentOnMoment(of recording: PracticeReport.Recording) {
        let seconds = Int(max(player.currentTime, 0))
        let at = Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
        let moment = "At \(at) in the \(recording.song) take: "
        let day = (report?.calendar ?? .current).startOfDay(for: recording.recordedAt)
        let earlier = draft[day: day]
        draft[day: day] = earlier.isEmpty ? moment : earlier + "\n" + moment
    }

    private func toggle(_ recording: PracticeReport.Recording) {
        if playback.sound == recording.id {
            player.stop()
            playback = .stopped
            return
        }
        unplayable = nil
        #if DEBUG
            // UI tests have no sound device to play to, and a take that
            // plays on until stopped holds still for its test to read.
            if UITestLibrary.isActive {
                playback = .playing(recording.id)
                return
            }
        #endif
        do {
            try player.play(PracticeReport.file(of: recording, in: url)) {
                playback = playback.ended(recording.id)
            }
            playback = .playing(recording.id)
        } catch {
            playback = .stopped
            unplayable = (recording.id, error)
            if case .notStarted = error { SoundNotStartedNote.announce(pressAgain: "Play") }
        }
    }
}

/// Why a report couldn't be read, and what to do about it.
private struct UnreadableReport: View {
    /// What it says can't be understood, which a newer PracticeKit may, or
    /// its file can't be opened at all.
    enum Reason {
        case notUnderstood, notOpened
    }

    let reason: Reason
    let url: URL
    let checkForUpdates: (() -> Void)?

    var body: some View {
        switch reason {
        case .notUnderstood:
            EmptyStateView(
                title: "Can't Read This Report", symbol: "doc.questionmark",
                message: "It may have been made by a newer PracticeKit: update to open it.",
                actions: checkForUpdates.map { [.init(title: "Check for Updates…", perform: $0)] }
                    ?? [])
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
        }
    }
}

#Preview("A month of practice, with takes") {
    let report = previewReport(.practiced(), takes: 2)
    return ReviewView(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher),
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

#Preview("A month of practice, dark") {
    let report = previewReport(.practiced(), takes: 2)
    return ReviewView(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher),
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
    .preferredColorScheme(.dark)
}

#Preview("Signed when the people couldn't be read") {
    let report = previewReport(.practiced())
    return ReviewView(
        url: previewReportURL,
        people: PeopleModel(journal: nil, problems: LibraryProblems(), defaults: .previews),
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

#Preview("No sessions in these days") {
    let report = previewReport(.empty())
    return ReviewView(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher),
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

#Preview("A report this version can't read") {
    ReviewView(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher),
        readReport: { _ in
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "A newer report's field"))
        },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

#Preview("A report whose file is missing") {
    ReviewView(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher),
        readReport: { _ in throw CocoaError(.fileReadNoSuchFile) },
        checkForUpdates: {}
    )
    .frame(width: 680, height: 800)
}

/// Where a preview's report would be; nothing is read there.
private let previewReportURL = URL(
    filePath: "/Previews/Sam.practicekit", directoryHint: .isDirectory)

/// A report on `library`'s last 30 days with `takes` of its songs' takes
/// along, made in memory as Share Practice Report makes one. Its last
/// session took help.
@MainActor
private func previewReport(
    _ library: PreviewLibrary, takes: Int = 0
) -> Result<PracticeReport, any Error> {
    Result {
        guard let journal = library.journal, let person = library.person else {
            throw CocoaError(.fileReadUnknown)
        }
        let end = Date.now
        let start = Calendar.current.date(byAdding: .day, value: -30, to: end) ?? end
        let sessions = try journal.sessions(for: person, in: DateInterval(start: start, end: end))
        if let last = sessions.max(by: { $0.startedAt < $1.startedAt }) {
            let helped = last.startedAt.addingTimeInterval(600)
            try journal.recordHelpShown("Three misses in a row", in: last, for: person, at: helped)
            try journal.recordHelpTaken(
                "Slow down 10 BPM.", in: last, for: person, at: helped.addingTimeInterval(10))
        }
        var report = try PracticeReport.make(
            from: journal, for: person, in: DateInterval(start: start, end: end))
        let songs = PreviewLibrary.playableSongs.prefix(takes)
        report.recordings = songs.enumerated().map { index, song in
            PracticeReport.Recording(
                song: song.name, recordedAt: end.addingTimeInterval(-Double(index + 1) * 86_400),
                speed: index == 0 ? 0.8 : 1)
        }
        return report
    }
}

import Journal
import Library
import PracticeVocabulary
import Reports
import SwiftUI

/// UI tests only: opens this week's report for review when the test's menu
/// command asks, or a copy of it as the file panel opens one; does
/// nothing in a release build.
struct ReviewsThisWeek: ViewModifier {
    let sharing: ReportSharing
    let journal: Journal
    let person: Person?
    let songs: [Song]
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        #if DEBUG
            content.onChange(of: sharing.reviewsThisWeek) { _, asked in
                guard asked, let person else { return }
                sharing.reviewsThisWeek = false
                if let url = UITestReview.write(journal: journal, person: person, songs: songs) {
                    openWindow(id: "review", value: url)
                }
            }
            .onChange(of: sharing.reviewsThisWeekFromACopy) { _, asked in
                guard asked, let person else { return }
                sharing.reviewsThisWeekFromACopy = false
                guard
                    let url = UITestReview.write(journal: journal, person: person, songs: songs),
                    let copy = UITestReview.copy(of: url)
                else { return }
                ReportFiles.open(copy, into: nil, checkForUpdates: nil) {
                    openWindow(id: "review", value: $0)
                }
            }
        #else
            content
        #endif
    }
}

#if DEBUG

    /// A reply taken in under UI test: what a test can ask for, "Song A",
    /// Ms. Lee's suggestion that the song is Able to Play, waiting on
    /// Today for the first person's answer.
    @MainActor
    enum UITestReply {
        static let variable = "PRACTICEKIT_UI_TEST_SUGGESTED_ABLE_TO_PLAY"

        static func suggestIfAsked(in journal: Journal) throws {
            guard let name = ProcessInfo.processInfo.environment[variable],
                let person = try journal.peopleAddingFirst(named: PeopleModel.firstName()).first
            else { return }
            try journal.receive(
                ReportSuggestion.Incoming(
                    replyItemID: UUID(), author: "Ms. Lee",
                    proposal: .status(.ableToPlay, of: SongID(sampleNamed: name))),
                for: person, sentAt: .now)
        }
    }

    /// Reviewing under UI test: the report a person would share for this
    /// week, written where the app can read it back, so a test can open the
    /// review window without a file panel.
    @MainActor
    enum UITestReview {
        /// Whether the report's takes can't be read, as the test asked:
        /// `PRACTICEKIT_UI_TEST_TAKES=unreadable`.
        static var takesUnreadable: Bool {
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_TAKES"] == "unreadable"
        }

        /// The report written this launch: asked for again, it opens
        /// again, as a reviewer opens the same file again.
        private static var written: URL?
        /// The format versions the test asks this week's report be written
        /// in, as another PracticeKit would write it, one each time it is
        /// asked for, in turn (`PRACTICEKIT_UI_TEST_REVIEWED_AS`: `older`,
        /// `newer`, by semicolons). Once none is left, it is this one's.
        private static var versionsAsked: [Int] = {
            let asked = ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_REVIEWED_AS"]
            return (asked?.split(separator: ";") ?? []).compactMap {
                switch $0 {
                // The first format's, which no version since reads.
                case "older": 1
                case "newer": PracticeReport.currentVersion + 1
                default: nil
                }
            }
        }()

        /// Writes this week's report, takes included, once a launch, and
        /// returns where; in the next version the test asks for, if any,
        /// afresh each time.
        static func write(journal: Journal, person: Person, songs: [Song]) -> URL? {
            guard versionsAsked.isEmpty else {
                return makeReport(
                    journal: journal, person: person, songs: songs,
                    version: versionsAsked.removeFirst())
            }
            if let written { return written }
            written = makeReport(journal: journal, person: person, songs: songs)
            return written
        }

        /// Whether the test asks the first reply sent to go where it can't
        /// be saved: `PRACTICEKIT_UI_TEST_REPLY_SAVE=fails`.
        private static let replySaveFails =
            ProcessInfo.processInfo.environment["PRACTICEKIT_UI_TEST_REPLY_SAVE"] == "fails"
        private static var hasFailedReplySave = false

        /// Where the first reply sent goes, as if chosen in its panel,
        /// when the test asks: a folder "Shared" under /dev/null, which
        /// holds no folder, so it can't be saved. Nil after, and when not
        /// asked: the panel asks.
        static func unsaveableReplyPlace() -> URL? {
            guard replySaveFails, !hasFailedReplySave else { return nil }
            hasFailedReplySave = true
            return URL(filePath: "/dev/null/Shared/Reply.practicekit")
        }

        /// A reply from Ms. Lee to the report written this launch, a
        /// comment on all its days, so taking it in saves, written where
        /// the app can open it: nil before a report is written, or if the
        /// reply couldn't be, which the test reads as nothing said.
        static func writeReply() -> URL? {
            guard let written else { return nil }
            let url = FileManager.default.temporaryDirectory.appending(
                path: "UITestReply-\(UUID().uuidString).practicekit")
            do {
                var reply = try PracticeReport.read(from: written).reply(by: "Ms. Lee")
                reply.comments = [.init(sessionID: nil, day: nil, text: "Steady week.")]
                try reply.write(to: url)
                return url
            } catch {
                // No reply: the test sees nothing said, and fails there.
                return nil
            }
        }

        /// A copy of the report at `url`, as another file of it: nil if
        /// it couldn't be made, which the test reads as no window.
        static func copy(of url: URL) -> URL? {
            let copy = FileManager.default.temporaryDirectory.appending(
                path: "UITestReview-\(UUID().uuidString).practicekit")
            do {
                try FileManager.default.copyItem(at: url, to: copy)
                return copy
            } catch {
                // No copy: the test sees no window open, and fails there.
                return nil
            }
        }

        private static func makeReport(
            journal: Journal, person: Person, songs: [Song],
            version: Int = PracticeReport.currentVersion
        ) -> URL? {
            let calendar = Calendar.current
            guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return nil }
            let url = FileManager.default.temporaryDirectory.appending(
                path: "UITestReview-\(UUID().uuidString).practicekit")
            let interval = DateInterval(start: week.start, end: .now)
            do {
                let draft = ReportDraft(
                    journal: journal, person: person, songs: songs, interval: interval,
                    takes: try ReportDraft.takes(
                        of: songs, recordedBy: person, in: interval, from: journal))
                let made = try draft.made()
                try made.report.write(to: url, recordings: made.recordings)
                guard version != PracticeReport.currentVersion else { return url }
                var report = try PracticeReport.read(from: url)
                report.version = version
                try report.write(to: url)
                return url
            } catch {
                // No review window opens, which the test waiting for it
                // finds.
                return nil
            }
        }
    }
#endif

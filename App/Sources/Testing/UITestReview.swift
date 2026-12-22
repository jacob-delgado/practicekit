import Journal
import Library
import PracticeVocabulary
import SwiftUI

/// UI tests only: opens this week's report for review when the test's menu
/// command asks; does nothing in a release build.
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
        /// The report written this launch: asked for again, it opens
        /// again, as a reviewer opens the same file again.
        private static var written: URL?

        /// Writes this week's report, takes included, once a launch, and
        /// returns where.
        static func write(journal: Journal, person: Person, songs: [Song]) -> URL? {
            if let written { return written }
            written = makeReport(journal: journal, person: person, songs: songs)
            return written
        }

        private static func makeReport(journal: Journal, person: Person, songs: [Song]) -> URL? {
            let calendar = Calendar.current
            guard let week = calendar.dateInterval(of: .weekOfYear, for: .now) else { return nil }
            let url = FileManager.default.temporaryDirectory.appending(
                path: "UITestReview-\(UUID().uuidString).practicekit")
            let interval = DateInterval(start: week.start, end: .now)
            let draft = ReportDraft(
                journal: journal, person: person, songs: songs, interval: interval,
                takes: ReportDraft.takes(of: songs, recordedBy: person, in: interval))
            return (try? draft.write(to: url)) == nil ? nil : url
        }
    }
#endif

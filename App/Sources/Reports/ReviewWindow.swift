import Foundation
import Reports
import SwiftUI

/// A report's review window: the reply of the person practicing, each
/// reviewer's being their own (docs/design.md, *Reports*). Choosing
/// another person shows that person's reply to the report, the one before
/// kept as its window would keep it closing, and asked about at Quit if
/// it couldn't be; choosing them again goes on with it as written.
struct ReviewWindow: View {
    let people: PeopleModel
    var checkForUpdates: (() -> Void)?
    /// Each reviewer's reply, as the window showed it, while it's open.
    @State private var replies: RepliesByReviewer

    /// The report at `url`, read by `readReport`, its replies kept in
    /// `library`: none in a preview, which keeps no replies.
    init(
        url: URL, people: PeopleModel, library: URL?,
        readReport: @escaping (URL) throws -> PracticeReport = PracticeReport.read(from:),
        checkForUpdates: (() -> Void)? = nil
    ) {
        self.people = people
        self.checkForUpdates = checkForUpdates
        _replies = State(
            initialValue: RepliesByReviewer(url: url, readReport: readReport, library: library))
    }

    var body: some View {
        let reviewer = ReviewView.reviewer(in: people)
        ReviewView(
            model: replies.reply(by: reviewer), people: people, checkForUpdates: checkForUpdates
        )
        .id(reviewer)
        // The window's content is rebuilt for the reply shown, which
        // VoiceOver would otherwise meet unannounced.
        .onChange(of: reviewer) { before, now in
            AccessibilityNotification.Announcement(
                "Showing \(now)'s reply. \(before)'s is kept."
            ).post()
        }
    }
}

extension FocusedValues {
    /// Sends the reply in the review window in front, for File › Send
    /// Reply….
    @Entry var sendReply: SendReply?
}

/// What File › Send Reply… does in the review window in front.
struct SendReply {
    let send: () -> Void
}

/// File › Send Reply… (⌘Return), the review window's Send Reply… in the
/// menu bar, where its shortcut is said. Not Return, which a comment
/// field takes as it is typed, where the window's Return sent a reply
/// half written.
struct SendReplyCommand: Commands {
    @FocusedValue(\.sendReply) private var sendReply

    var body: some Commands {
        // Beside Share Practice Report… and Open Report or Reply…, in the
        // group the library's commands add to first. Not after Save's:
        // in an app without documents, what follows it isn't shown.
        CommandGroup(after: .newItem) {
            Button("Send Reply…") { sendReply?.send() }
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(sendReply == nil)
        }
    }
}

#Preview("Ms. Lee's reply to a month of practice") {
    let report = previewReport(.practiced(), takes: 2)
    return ReviewWindow(
        url: previewReportURL, people: .preview(["Ms. Lee"], role: .teacher), library: nil,
        readReport: { _ in try report.get() }
    )
    .frame(width: 680, height: 800)
}

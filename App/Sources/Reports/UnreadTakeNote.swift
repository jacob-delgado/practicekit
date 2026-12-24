import AppKit
import SwiftUI

/// What to do about a take in a report under review whose sound couldn't
/// be read: a report still copying or downloading reads once it is whole,
/// else the person who sent it sends it again. Try Again plays it again;
/// the report shows in Finder, to see it copied. Its buttons are plain,
/// so Return never tries a take again unseen.
struct UnreadTakeNote: View {
    /// The report's sender, as it names them; empty when it doesn't.
    let sender: String
    /// The report's package.
    let report: URL
    let tryAgain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TintedIconLabel.problem(Self.sentence(sender: sender))
            HStack {
                Button("Show Report in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([report])
                }
                Button("Try Again", action: tryAgain)
            }
        }
    }

    /// Tells VoiceOver the note's sentence, as a press fails: the press
    /// moved no focus to the note, and Try Again failing again leaves it
    /// on screen as it was, so its appearing can't be what speaks.
    static func announce(sender: String) {
        AccessibilityNotification.Announcement(sentence(sender: sender)).post()
    }

    /// What went wrong and what to do, the sender named as the report
    /// names them, or as who sent it.
    private static func sentence(sender: String) -> String {
        let who = sender.isEmpty ? "the person who sent it" : sender
        return "This take's sound couldn't be read. If the report is still copying or "
            + "downloading (Show Report in Finder shows it), wait for it to finish, then "
            + "click Try Again. Otherwise, ask \(who) to send the report again."
    }
}

#Preview("A take that couldn't be read") {
    UnreadTakeNote(sender: "Sam", report: URL(filePath: "/Reports/Sam.practicekit")) {}
        .frame(width: 560)
        .padding()
}

#Preview("A take that couldn't be read, from a report naming no one") {
    UnreadTakeNote(sender: "", report: URL(filePath: "/Reports/Report.practicekit")) {}
        .frame(width: 560)
        .padding()
}

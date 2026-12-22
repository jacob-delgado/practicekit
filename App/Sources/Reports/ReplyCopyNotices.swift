import AppKit
import Library
import Reports
import SwiftUI

/// What went wrong with this Mac's copies of the reply to `name`, the one
/// sent and the one being written, each said with what can be done about
/// it, above Send Reply…, as a caution comes before what it's about. One
/// Try Again tries them all, beside the first that can.
struct ReplyCopyNotices: View {
    let name: String
    let sent: ReviewModel.SentProblem?
    let written: ReviewModel.WrittenProblem?
    let writtenKeeping: ReviewModel.WrittenKeeping
    let tryAgain: () -> Void
    let checkForUpdates: (() -> Void)?

    var body: some View {
        ForEach(notices, id: \.sentence) { notice in
            HStack(alignment: .firstTextBaseline) {
                TintedIconLabel.problem(notice.sentence)
                Spacer()
                notice.action.map(button)
            }
        }
    }

    private enum Action {
        case tryAgain
        case showInFinder(URL)
        case checkForUpdates
    }

    private struct Notice {
        let sentence: String
        let action: Action?
    }

    /// What to check before trying again when a copy couldn't be read:
    /// the copies are kept in the library's folder, which may be out of
    /// reach.
    private static let checkTheFolder = "\(LibraryLocation.checkTheFolder), then click Try Again."

    /// Whether either copy couldn't be read.
    private var isACopyUnread: Bool { sent == .notRead || written == .notRead }

    /// Each copy's trouble, the sent one's first; Try Again only beside
    /// the first that can, with the drive to check when a copy couldn't
    /// be read, and a reply as written not kept unsaid where its copy's
    /// trouble says so already.
    private var notices: [Notice] {
        var notices: [Notice] = []
        if let sent {
            notices.append(Notice(sentence: sent.sentence(sentTo: name), action: action(for: sent)))
        }
        if let written {
            notices.append(
                Notice(sentence: written.sentence(writtenTo: name), action: action(for: written)))
        }
        if written != .newerVersion, let notKept = writtenKeeping.sentence(writtenTo: name) {
            notices.append(Notice(sentence: notKept, action: .tryAgain))
        }
        var isTryAgainOffered = false
        return notices.map { notice in
            guard case .tryAgain = notice.action else { return notice }
            defer { isTryAgainOffered = true }
            if isTryAgainOffered { return Notice(sentence: notice.sentence, action: nil) }
            guard isACopyUnread else { return notice }
            return Notice(sentence: "\(notice.sentence) \(Self.checkTheFolder)", action: .tryAgain)
        }
    }

    private func action(for problem: ReviewModel.SentProblem) -> Action? {
        switch problem {
        case .notRead, .notKept: .tryAgain
        case .damaged(let keptAs): .showInFinder(keptAs)
        case .newerVersion: checkForUpdates.map { _ in .checkForUpdates }
        }
    }

    private func action(for problem: ReviewModel.WrittenProblem) -> Action? {
        switch problem {
        case .notRead: .tryAgain
        case .damaged(let keptAs): .showInFinder(keptAs)
        case .newerVersion: checkForUpdates.map { _ in .checkForUpdates }
        }
    }

    @ViewBuilder
    private func button(_ action: Action) -> some View {
        switch action {
        case .tryAgain: Button("Try Again", action: tryAgain)
        case .showInFinder(let file):
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        case .checkForUpdates:
            if let checkForUpdates { Button("Check for Updates…", action: checkForUpdates) }
        }
    }
}

#Preview("Each copy's trouble, one Try Again") {
    Form {
        Section {
            ReplyCopyNotices(
                name: "Sam", sent: .notRead,
                written: .damaged(keptAs: URL(filePath: "/tmp/reply.written.damaged.json")),
                writtenKeeping: .notKept, tryAgain: {}, checkForUpdates: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: 680)
}

#Preview("A reply written by a newer PracticeKit") {
    Form {
        Section {
            ReplyCopyNotices(
                name: "Sam", sent: nil, written: .newerVersion, writtenKeeping: .notKept,
                tryAgain: {}, checkForUpdates: {})
        }
    }
    .formStyle(.grouped)
    .frame(width: 680)
}

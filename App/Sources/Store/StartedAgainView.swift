import Journal
import SwiftUI

/// All that started again as PracticeKit last started a new practice
/// history, or found a library's own from an earlier version, where the
/// earlier takes are and what to do (Help › What Started Again): the
/// notice said it once, to whoever opened the app, so anyone else who
/// practices here, or the same person later, reads it here.
struct StartedAgainView: View {
    let host: JournalHost

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(host.shownNotices, id: \.self) { notice in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(notice.title).paneTitleStyle()
                            ForEach(notice.account, id: \.self) { paragraph in
                                AccountParagraphView(paragraph: paragraph)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(20)
            }
            HStack {
                Spacer()
                Button("Show in Finder") { host.showLibraryInFinder() }
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(minWidth: 420, minHeight: 320)
    }
}

/// A paragraph of the account: its words, or its steps, numbered.
private struct AccountParagraphView: View {
    let paragraph: AccountParagraph

    var body: some View {
        switch paragraph {
        case .words(let words):
            Text(words)
        case .steps(let steps):
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(index + 1).").monospacedDigit()
                        Text(step)
                    }
                }
            }
        }
    }
}

/// Help › What Started Again, once a notice that PracticeKit started
/// afresh was shown on this Mac; never on one where nothing did.
struct StartedAgainCommand: Commands {
    let host: JournalHost
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(after: .help) {
            if !host.shownNotices.isEmpty {
                Button("What Started Again") { openWindow(id: StartedAgainView.windowID) }
            }
        }
    }
}

extension StartedAgainView {
    /// The window's scene's ID.
    static let windowID = "startedAgain"
}

#if DEBUG
    #Preview("After a change of shape") {
        StartedAgainView(
            host: JournalHost(
                previewing: .unavailable(.saveFailed(nil), triedAgain: false), shown: [.newShape])
        )
        .frame(width: 520, height: 520)
    }

    #Preview("A library's own, from an earlier version") {
        StartedAgainView(
            host: JournalHost(
                previewing: .unavailable(.saveFailed(nil), triedAgain: false),
                shown: [.keptInLibrary])
        )
        .frame(width: 520, height: 520)
    }

    #Preview("After both, dark") {
        StartedAgainView(
            host: JournalHost(
                previewing: .unavailable(.saveFailed(nil), triedAgain: false),
                shown: [.newShape, .keptInLibrary])
        )
        .frame(width: 520, height: 520)
        .preferredColorScheme(.dark)
    }
#endif

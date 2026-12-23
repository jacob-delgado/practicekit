import SwiftUI

/// The HIG empty-state layout (symbol, title, explanation), built from plain
/// views rather than `ContentUnavailableView`: that view renders the symbol
/// inside the title's accessibility element, which fails the contrast audit.
struct EmptyStateView: View {
    let title: String
    let symbol: String
    let message: String
    /// A line under the message, apart from it: what the screen can't
    /// do, said before it is tried; nil when there is none.
    var note: String?
    /// How far work the message says is under way has come, from 0 to 1,
    /// drawn as a bar under it; nil when nothing is under way.
    var progress: Double?
    /// The buttons that do what the message says to, the likeliest first.
    var actions: [Action] = []

    /// A button's title, its key if it has one, and what it does.
    struct Action: Identifiable {
        let title: String
        var shortcut: KeyboardShortcut?
        let perform: () -> Void
        var id: String { title }
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            // Primary, not secondary: the secondary gray falls just short of the
            // accessibility audit's contrast minimum for body-size text.
            Text(message)
                .frame(maxWidth: 480)
            if let note {
                // Primary too, for the same audit.
                Text(note).frame(maxWidth: 480)
            }
            if let progress {
                ProgressView(value: progress)
                    .frame(maxWidth: 240)
                    .accessibilityLabel(title)
            }
            HStack {
                ForEach(actions) { action in
                    Button(action.title, action: action.perform)
                        .keyboardShortcut(action.shortcut)
                }
            }
        }
        .multilineTextAlignment(.center)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

// Framed as the window's detail at its smallest: 760 less the sidebar as
// it opens (240).
#Preview("No songs yet") {
    EmptyStateView(
        title: "No Songs Yet", symbol: "music.note.list",
        message: "Drag songs into this window, or click Import Songs.",
        actions: [.init(title: "Import Songs…") {}]
    )
    .frame(width: 520, height: 420)
}

#Preview("No songs yet, dark") {
    EmptyStateView(
        title: "No Songs Yet", symbol: "music.note.list",
        message: "Drag songs into this window, or click Import Songs.",
        actions: [.init(title: "Import Songs…") {}]
    )
    .frame(width: 520, height: 420)
    .preferredColorScheme(.dark)
}

#Preview("With a button") {
    EmptyStateView(
        title: "Can't Read This Report", symbol: "doc.questionmark",
        message: "It may have been made by a newer PracticeKit: update to open it.",
        actions: [.init(title: "Check for Updates…") {}]
    )
    .frame(width: 520, height: 420)
}

#Preview("A long message, three buttons") {
    EmptyStateView(
        title: "Can't Play “Harbor Road”", symbol: "waveform.slash",
        message:
            "This song's separated tracks couldn't be read. Check that your library's folder "
            + "opens in Finder (Settings › Library › Show in Finder). If it's on an external "
            + "drive, check that the drive is connected. Then try again, or import the song again.",
        actions: [
            .init(title: "Try Again") {}, .init(title: "Show in Finder") {},
            .init(title: "Import Again…") {},
        ]
    )
    .frame(width: 520, height: 420)
}

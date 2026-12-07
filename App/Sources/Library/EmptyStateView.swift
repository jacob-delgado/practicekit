import SwiftUI

/// The HIG empty-state layout (symbol, title, explanation), built from plain
/// views rather than `ContentUnavailableView`: that view renders the symbol
/// inside the title's accessibility element, which fails the contrast audit.
struct EmptyStateView: View {
    let title: String
    let symbol: String
    let message: String
    /// The buttons that do what the message says to, the likeliest first.
    var actions: [Action] = []

    /// A button's title and what it does.
    struct Action: Identifiable {
        let title: String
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
            // Primary, not secondary: the secondary gray falls just short of the
            // accessibility audit's contrast minimum for body-size text.
            Text(message)
                .frame(maxWidth: 480)
            HStack {
                ForEach(actions) { Button($0.title, action: $0.perform) }
            }
        }
        .multilineTextAlignment(.center)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

#Preview {
    EmptyStateView(
        title: "No Songs Yet", symbol: "music.note.list",
        message: "Songs you add to your library appear here.")
}

#Preview("With a button") {
    EmptyStateView(
        title: "Can't Read This Report", symbol: "doc.questionmark",
        message: "It may have been made by a newer PracticeKit: update to open it.",
        actions: [.init(title: "Check for Updates…") {}])
}

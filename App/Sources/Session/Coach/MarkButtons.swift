import Practice
import SwiftUI

/// A run's two marks, each with its key beside it, since a hand on the
/// guitar reaches for a key, not the pointer: Clean on Return and Miss on
/// Delete, the Session menu's shortcuts, which a page-turner pedal sends.
/// What the two keys answer can be named otherwise ("Kept Going" and
/// "Stopped"). In a row, or one under the other where a row doesn't fit.
struct MarkButtons: View {
    /// What Return answers.
    var clean = "Clean"
    /// What Delete answers.
    var miss = "Miss"
    let mark: (Rep) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { buttons }
            VStack(alignment: .leading) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 4) {
            Button(clean) { mark(.clean) }
                .help("\(clean) (Return)")
                .accessibilityHint("Or press Return.")
            KeyCap(symbol: "↩", key: "Return")
        }
        HStack(spacing: 4) {
            Button(miss) { mark(.miss) }
                .help("\(miss) (Delete)")
                .accessibilityHint("Or press Delete.")
            KeyCap(symbol: "⌫", key: "Delete")
        }
    }
}

/// A key as the keyboard marks it ("↩ Return"), on a faint fill: an
/// outline would read as a small button. VoiceOver skips it, as the
/// button's hint says the key.
struct KeyCap: View {
    let symbol: String
    let key: String

    var body: some View {
        Text("\(symbol) \(key)")
            .font(.caption)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.quaternary, in: .rect(cornerRadius: 4))
            .accessibilityHidden(true)
    }
}

#Preview("Clean and Miss") {
    MarkButtons { _ in }
        .padding()
        .frame(width: 280)
}

#Preview("Named otherwise, narrow") {
    MarkButtons(clean: "Kept Going", miss: "Stopped") { _ in }
        .padding()
        .frame(width: 200)
}

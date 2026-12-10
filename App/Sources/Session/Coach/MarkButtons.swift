import Practice
import SwiftUI

/// A run's two marks, each with its key beside it, since a hand on the
/// guitar reaches for a key, not the pointer: Clean on Return and Miss on
/// Delete, the Session menu's shortcuts, which a page-turner pedal sends.
/// What the two keys answer can be named otherwise ("Kept Going" and
/// "Stopped"). In a row; in a row with only the keys' symbols where the
/// names don't fit, as longer answers often don't; or one under the other.
struct MarkButtons: View {
    /// What Return answers.
    var clean = "Clean"
    /// What Delete answers.
    var miss = "Miss"
    let mark: (Rep) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { buttons(keys: .named) }
            HStack { buttons(keys: .symbolOnly) }
            VStack(alignment: .leading) { buttons(keys: .named) }
        }
    }

    @ViewBuilder
    private func buttons(keys: KeyCap.Style) -> some View {
        HStack(spacing: 4) {
            Button(clean) { mark(.clean) }
                .help("\(clean) (Return)")
                .accessibilityHint("Or press Return.")
            KeyCap(symbol: "↩", key: "Return", style: keys)
        }
        HStack(spacing: 4) {
            Button(miss) { mark(.miss) }
                .help("\(miss) (Delete)")
                .accessibilityHint("Or press Delete.")
            KeyCap(symbol: "⌫", key: "Delete", style: keys)
        }
    }
}

/// A key as the keyboard marks it ("↩ Return"), on a faint fill: an
/// outline would read as a small button. VoiceOver skips it, as the
/// button's hint says the key.
struct KeyCap: View {
    /// How much of the key it shows.
    enum Style {
        /// Its symbol and name: "↩ Return".
        case named
        /// Its symbol alone, where a row has no room for the name: "↩".
        case symbolOnly
    }

    let symbol: String
    let key: String
    var style = Style.named

    var body: some View {
        Text(style == .named ? "\(symbol) \(key)" : symbol)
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

#Preview("Named otherwise, a coach's width") {
    MarkButtons(clean: "Kept Going", miss: "Stopped") { _ in }
        .padding()
        .frame(width: 330)
}

#Preview("Named otherwise, narrow") {
    MarkButtons(clean: "Kept Going", miss: "Stopped") { _ in }
        .padding()
        .frame(width: 200)
}

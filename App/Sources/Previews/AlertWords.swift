#if DEBUG
    import SwiftUI

    /// An alert's or a dialog's words, laid out as the Mac lays out an
    /// alert, for a preview: one presented in a preview crashes the
    /// preview's host (Xcode 27.3, macOS 27.3), so a file that presents one
    /// previews its words this way, as `scripts/check-previews.sh` asks.
    struct AlertWords: View {
        let title: String
        let message: String
        /// The buttons' titles, the default (Return's) first.
        var buttons: [String] = []

        var body: some View {
            VStack(spacing: 12) {
                // An alert's title is bold at 13 points and its message 11,
                // as the system draws them.
                VStack(spacing: 8) {
                    Text(title).font(.headline)
                    Text(message).font(.subheadline)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 6) {
                    ForEach(Array(buttons.enumerated()), id: \.offset) { index, title in
                        let button = Button {
                        } label: {
                            Text(title).frame(maxWidth: .infinity)
                        }
                        if index == 0 {
                            button.buttonStyle(.borderedProminent)
                        } else {
                            button
                        }
                    }
                    .controlSize(.large)
                }
            }
            .frame(width: 260)
            .padding(20)
        }
    }

    #Preview("A question with two answers") {
        AlertWords(
            title: "Stop the session?", message: "What you practiced is kept.",
            buttons: ["Stop", "Keep Practicing"])
    }
#endif

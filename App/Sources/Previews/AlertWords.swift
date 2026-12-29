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
                // Two buttons side by side, the default on the right, as
                // the Mac sets an alert's two; more, one under another,
                // the default on top.
                if buttons.count == 2 {
                    HStack(spacing: 8) {
                        button(buttons[1], isDefault: false)
                        button(buttons[0], isDefault: true)
                    }
                    .controlSize(.large)
                } else {
                    VStack(spacing: 6) {
                        ForEach(Array(buttons.enumerated()), id: \.offset) { index, title in
                            button(title, isDefault: index == 0)
                        }
                    }
                    .controlSize(.large)
                }
            }
            .frame(width: 260)
            .padding(20)
        }

        /// A button titled `title`, prominent when it is the default.
        @ViewBuilder
        private func button(_ title: String, isDefault: Bool) -> some View {
            let button = Button {
            } label: {
                Text(title).frame(maxWidth: .infinity)
            }
            if isDefault {
                button.buttonStyle(.borderedProminent)
            } else {
                button
            }
        }
    }

    #Preview("A question with two answers") {
        AlertWords(
            title: "Stop the session?", message: "What you practiced is kept.",
            buttons: ["Stop", "Keep Practicing"])
    }

    #Preview("A problem with three answers") {
        AlertWords(
            title: "Couldn’t Move to the Trash",
            message: "“Harbor Road” couldn’t be moved to the Trash. Check that you can open "
                + "its folder in Finder, then try again.",
            buttons: ["Try Again", "Show in Finder", "OK"])
    }
#endif

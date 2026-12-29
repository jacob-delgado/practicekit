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
        /// The title of the button given the destructive role, if any,
        /// drawn red, as the Mac draws it.
        var destructive: String?
        /// Whether the first button is the default, Return's. In a
        /// SwiftUI alert or confirmation dialog whose first button is
        /// destructive, neither it nor Cancel is, Cancel taking Escape,
        /// unless the alert makes it the default (measured in a bare app
        /// on macOS 27.3).
        var hasDefault = true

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
                AlertButtons {
                    ForEach(Array(buttons.enumerated()), id: \.offset) { index, title in
                        button(title, isDefault: hasDefault && index == 0)
                    }
                }
                .controlSize(.large)
            }
            .frame(width: 260)
            .padding(20)
        }

        /// A button titled `title`, prominent when it is the default, and
        /// red when it is the destructive one.
        @ViewBuilder
        private func button(_ title: String, isDefault: Bool) -> some View {
            let isDestructive = title == destructive
            let button = Button {
            } label: {
                Text(title).frame(maxWidth: .infinity)
                    .foregroundStyle(isDestructive && !isDefault ? .red : .primary)
            }
            if isDefault {
                button.buttonStyle(.borderedProminent).tint(isDestructive ? .red : .accentColor)
            } else {
                button
            }
        }
    }

    /// An alert's buttons, given the default first, as the Mac sets them:
    /// two side by side, as wide as each other, the default on the right,
    /// when the wider title fits in half the width; otherwise one under
    /// another, the default on top.
    private struct AlertButtons: Layout {
        /// The gap between two buttons side by side.
        private let sideBySideGap: CGFloat = 8
        /// The gap between buttons one under another.
        private let stackedGap: CGFloat = 6

        func sizeThatFits(
            proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
        ) -> CGSize {
            let width = proposal.width ?? 260
            let heights = subviews.map { $0.sizeThatFits(.init(width: width, height: nil)).height }
            let height =
                sideBySide(subviews, in: width)
                ? heights.max() ?? 0
                : heights.reduce(0, +) + stackedGap * CGFloat(max(subviews.count - 1, 0))
            return CGSize(width: width, height: height)
        }

        func placeSubviews(
            in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
        ) {
            if sideBySide(subviews, in: bounds.width) {
                let half = (bounds.width - sideBySideGap) / 2
                // The default, given first, on the right.
                for (place, subview) in subviews.reversed().enumerated() {
                    let left = bounds.minX + CGFloat(place) * (half + sideBySideGap)
                    subview.place(
                        at: CGPoint(x: left, y: bounds.minY),
                        proposal: .init(width: half, height: nil))
                }
                return
            }
            var top = bounds.minY
            for subview in subviews {
                let size = subview.sizeThatFits(.init(width: bounds.width, height: nil))
                subview.place(
                    at: CGPoint(x: bounds.minX, y: top),
                    proposal: .init(width: bounds.width, height: nil))
                top += size.height + stackedGap
            }
        }

        /// Whether two buttons sit side by side in `width`: each title
        /// fits in half of it.
        private func sideBySide(_ subviews: Subviews, in width: CGFloat) -> Bool {
            let half = (width - sideBySideGap) / 2
            return subviews.count == 2
                && subviews.allSatisfy { $0.sizeThatFits(.unspecified).width <= half }
        }
    }

    #Preview("A question with two answers") {
        AlertWords(
            title: "Stop the session?", message: "What you practiced is kept.",
            buttons: ["Stop", "Keep Practicing"])
    }

    #Preview("A problem with three answers") {
        AlertWords(
            title: "Couldn't Move to the Trash",
            message: "“Harbor Road” couldn't be moved to the Trash. Check that you can open "
                + "its folder in Finder, then try again.",
            buttons: ["Try Again", "Show in Finder", "OK"])
    }

    #Preview("A destructive answer, no default") {
        AlertWords(
            title: "Delete “Take 3”?", message: "It can't be put back.",
            buttons: ["Delete", "Cancel"], destructive: "Delete", hasDefault: false)
    }

    #Preview("Two answers too long to sit side by side") {
        AlertWords(
            title: "Couldn't Open",
            message: "This reply is from a newer version of PracticeKit. Check for updates, then "
                + "open it again.",
            buttons: ["Check for Updates…", "Cancel"])
    }
#endif

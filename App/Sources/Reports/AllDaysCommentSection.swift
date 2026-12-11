import SwiftUI

/// A reviewer's comment on all a report's days, which a report with no
/// session, or with many, needs most. Its field opens from a button, as a
/// field on the page would take the keyboard as the window opens; once
/// written, it stays open.
struct AllDaysCommentSection: View {
    @Binding var text: String
    @State private var isOpen = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Section("All these days") {
            if isOpen || !text.isEmpty {
                TextField(
                    "Comment on all these days", text: $text,
                    prompt: Text("A comment on all these days"), axis: .vertical
                )
                // A grouped form shows no title for it, so name it for
                // VoiceOver.
                .accessibilityLabel("Comment on all these days")
                .focused($isFocused)
                // Focused once it's on screen, when asked for: AppKit won't
                // make a field first responder while it is still being
                // added.
                .task {
                    guard isOpen else { return }
                    try? await Task.sleep(for: .milliseconds(50))
                    isFocused = true
                }
            } else {
                Button("Comment on All These Days…") { isOpen = true }
            }
        }
    }
}

#Preview("Not asked for yet") {
    @Previewable @State var text = ""
    Form { AllDaysCommentSection(text: $text) }
        .formStyle(.grouped)
        .frame(width: 600)
}

#Preview("A comment written") {
    @Previewable @State var text =
        "A steady week. Keep the chorus slow until it's clean five times in a row, then move up."
    Form { AllDaysCommentSection(text: $text) }
        .formStyle(.grouped)
        .frame(width: 600)
}

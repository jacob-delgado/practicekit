import SwiftUI

/// A reviewer's comment, as many lines as it takes: Return starts a new
/// line, as in any text a person writes at length, and ⌘Return sends
/// the reply (File › Send Reply…). A text field would end the comment at
/// Return instead and select all of it, so the next key typed replaced
/// it. Named `name` for VoiceOver, it shows `prompt` while empty, as a
/// field would, and gives it to VoiceOver as its hint.
struct CommentEditor: View {
    let name: String
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextEditor(text: $text)
            .font(.body)
            .frame(minHeight: 48)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(prompt)
                        .font(.body)
                        .foregroundStyle(.placeholder)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        // The comment's name says what it's for.
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel(name)
            // VoiceOver hears the prompt the field shows while empty.
            .accessibilityHint(text.isEmpty ? prompt : "")
    }
}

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
                CommentEditor(
                    name: "Comment on all these days", prompt: "A comment on all these days",
                    text: $text
                )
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

#Preview("A comment, empty") {
    @Previewable @State var text = ""
    Form {
        CommentEditor(name: "Comment on Monday", prompt: "A comment on the whole day", text: $text)
    }
    .formStyle(.grouped)
    .frame(width: 600)
}

#Preview("A comment of two lines") {
    @Previewable @State var text =
        "Lovely tone in the chorus.\nKeep the bridge slow until it's clean."
    Form {
        CommentEditor(name: "Comment on Monday", prompt: "A comment on the whole day", text: $text)
    }
    .formStyle(.grouped)
    .frame(width: 600)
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

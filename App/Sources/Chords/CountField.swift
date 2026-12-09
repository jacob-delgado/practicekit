import SwiftUI

/// A count drawn as a field, which opens to type the number when clicked
/// or when a digit is pressed, as ``TempoField`` opens to type a tempo.
/// Return or clicking away sets it (kept within `range`); Escape, or the
/// count changed another way, leaves it as it was. The field takes the
/// keyboard only once opened, so Space and Return keep working on the page;
/// until it has it, the page types the digits into it (``FieldTyping``).
struct CountField: View {
    /// What is counted, as VoiceOver names it: "Clean changes".
    let title: String
    @Binding var count: Int
    let range: ClosedRange<Int>
    /// How the count reads: "21 clean changes".
    let text: String
    /// Whether the field is open, and how: while it is, Return sets the
    /// count, and what Return otherwise does waits.
    @Binding var entry: FieldEntry
    @State private var typing = FieldTyping()
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if entry.isOpen { field } else { button }
        }
        .background { typingKeys }
    }

    private var field: some View {
        TextField(text: $typing.text, selection: $typing.selection) { Text(title) }
            .monospacedDigit()
            .frame(minWidth: 64)
            .fixedSize()
            .multilineTextAlignment(.trailing)
            .focused($isFocused)
            .onSubmit(commit)
            .onExitCommand { entry = .closed }
            .onChange(of: isFocused) {
                if !isFocused { commit() }
            }
            .onChange(of: typing.selection) {
                let text = typing.text
                typing.followSelection(opened: entry) { FieldEditor.moveCursorToEnd(of: text) }
            }
            // Focus once the field is on screen: AppKit won't make a
            // field first responder while it is still being added.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                isFocused = true
            }
            .task(id: isFocused) { await stopAwaitingFocusSelectAllAfterAWhile() }
            .accessibilityLabel(title)
            // Stepped with − or + while typing: the typing gives way to
            // it, so a Return after can't set what was typed over it.
            .onChange(of: count) {
                if count != typedCount { entry = .closed }
            }
    }

    private var button: some View {
        Button {
            typing = FieldTyping(text: "\(count)")
            entry = .clicked
        } label: {
            Text(text).monospacedDigit().modifier(FieldLook(isOn: true))
        }
        .buttonStyle(.plain)
        .help("Click or type a number")
        .accessibilityLabel(title)
        .accessibilityValue("\(count)")
        .accessibilityHint("Type a number")
    }

    /// The digits and Return, while the field doesn't have the keyboard:
    /// the first digit opens the field with it typed, each after it types
    /// into it, and Return sets what was typed, so none goes to the page,
    /// where Return is a session's Clean. A field with the keyboard takes
    /// its keys before these.
    private var typingKeys: some View {
        Group {
            ForEach(0..<10, id: \.self) { digit in
                Button("Type \(digit)") { press(digit) }
                    .keyboardShortcut(KeyEquivalent(Character("\(digit)")), modifiers: [])
            }
            Button("Set the Count", action: commit)
                .keyboardShortcut(entry.isOpen ? KeyboardShortcut(.return, modifiers: []) : nil)
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private func press(_ digit: Int) {
        if entry.isOpen {
            typing.type("\(digit)", opened: entry)
        } else {
            typing = FieldTyping(text: "\(digit)")
        }
        entry = .typing
    }

    /// Has the next digit type at the field's selection, should the field
    /// have the keyboard a while and never select all.
    private func stopAwaitingFocusSelectAllAfterAWhile() async {
        guard isFocused else { return }
        do {
            try await Task.sleep(for: FieldEntry.longestWaitForTheKeyboard)
        } catch {
            // Cancelled: the field closed or lost the keyboard first.
            return
        }
        typing.stopAwaitingFocusSelectAll()
    }

    /// The count typed; nil when what's typed isn't a whole number.
    private var typedCount: Int? {
        Int(typing.text.trimmingCharacters(in: .whitespaces))
    }

    /// Sets the typed count, if it is a whole number, within the range.
    private func commit() {
        guard entry.isOpen else { return }
        if let number = typedCount {
            count = min(max(number, range.lowerBound), range.upperBound)
        }
        entry = .closed
    }
}

#Preview("A count to click") {
    @Previewable @State var count = 21
    @Previewable @State var entry = FieldEntry.closed
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        entry: $entry
    )
    .padding()
}

#Preview("A count being typed") {
    @Previewable @State var count = 21
    @Previewable @State var entry = FieldEntry.clicked
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        entry: $entry
    )
    .padding()
}

import SwiftUI

/// A count drawn as a field, which opens to type the number when clicked
/// or when a digit is pressed, as ``TempoField`` opens to type a tempo.
/// Return or clicking away sets it (kept within `range`); Escape, or the
/// count changed another way, leaves it as it was. The field takes the
/// keyboard only once opened, so Space and Return keep working on the page.
struct CountField: View {
    /// What is counted, as VoiceOver names it: "Clean changes".
    let title: String
    @Binding var count: Int
    let range: ClosedRange<Int>
    /// How the count reads: "21 clean changes".
    let text: String
    /// Whether the field is open: while it is, Return sets the count, and
    /// what Return otherwise does waits.
    @Binding var isEditing: Bool
    @State private var typed = ""
    @State private var selection: TextSelection?
    /// Whether the field opened on digits pressed, so the next one types
    /// after them rather than over them.
    @State private var typesAfterDigits = false
    /// Whether the field takes the keys itself: once it has the keyboard
    /// and its cursor is placed. Until then the keys behind it take the
    /// digits and Return, so none goes to the page or types over the
    /// digits that opened it.
    @State private var takesKeys = false
    @FocusState private var isFocused: Bool

    var body: some View {
        Group {
            if isEditing { field } else { button }
        }
        .background { keysUntilFieldTypes }
    }

    private var field: some View {
        TextField(text: $typed, selection: $selection) { Text(title) }
            .monospacedDigit()
            .frame(minWidth: 64)
            .fixedSize()
            .multilineTextAlignment(.trailing)
            .focused($isFocused)
            .onSubmit(commit)
            .onExitCommand { isEditing = false }
            .onChange(of: isFocused) {
                if !isFocused { commit() }
            }
            // Focus once the field is on screen: AppKit won't make a
            // field first responder while it is still being added.
            .task {
                try? await Task.sleep(for: .milliseconds(50))
                isFocused = true
            }
            .task(id: isFocused) { await takeKeysOnceFocused() }
            .accessibilityLabel(title)
            // Stepped with − or + while typing: the typing gives way to
            // it, so a Return after can't set what was typed over it.
            .onChange(of: count) {
                if count != Int(typed.trimmingCharacters(in: .whitespaces)) { isEditing = false }
            }
    }

    private var button: some View {
        Button {
            typed = "\(count)"
            typesAfterDigits = false
            takesKeys = false
            selection = nil
            isEditing = true
        } label: {
            Text(text).monospacedDigit().modifier(FieldLook(isOn: true))
        }
        .buttonStyle(.plain)
        .help("Click or type a number")
        .accessibilityLabel(title)
        .accessibilityValue("\(count)")
        .accessibilityHint("Type a number")
    }

    /// The keys the field takes, until it types them itself: the first
    /// digit opens the field with it typed, each after it types on, and
    /// Return sets what was typed, so none goes to the page (where Return
    /// is a session's Clean) before the field shows.
    private var keysUntilFieldTypes: some View {
        Group {
            ForEach(0..<10, id: \.self) { digit in
                Button("Type \(digit)") { press(digit) }
                    .keyboardShortcut(
                        isEditing && takesKeys
                            ? nil
                            : KeyboardShortcut(KeyEquivalent(Character("\(digit)")), modifiers: []))
            }
            Button("Set the Count", action: commit)
                .keyboardShortcut(
                    isEditing && !takesKeys ? KeyboardShortcut(.return, modifiers: []) : nil)
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private func press(_ digit: Int) {
        if isEditing, typesAfterDigits {
            typed += "\(digit)"
            return
        }
        if !isEditing { takesKeys = false }
        typed = "\(digit)"
        typesAfterDigits = true
        selection = nil
        isEditing = true
    }

    /// Hands the keys to the field a moment after it has the keyboard,
    /// once focus has selected all: digits pressed to open it keep the
    /// cursor after them, and from then on the field types.
    private func takeKeysOnceFocused() async {
        guard isFocused else { return }
        do {
            try await Task.sleep(for: .milliseconds(50))
        } catch {
            // Cancelled: the field closed or lost the keyboard first.
            return
        }
        if typesAfterDigits { selection = TextSelection(insertionPoint: typed.endIndex) }
        takesKeys = true
    }

    /// Sets the typed count, if it is a whole number, within the range.
    private func commit() {
        guard isEditing else { return }
        if let number = Int(typed.trimmingCharacters(in: .whitespaces)) {
            count = min(max(number, range.lowerBound), range.upperBound)
        }
        isEditing = false
    }
}

#Preview("A count to click") {
    @Previewable @State var count = 21
    @Previewable @State var isEditing = false
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        isEditing: $isEditing
    )
    .padding()
}

#Preview("A count being typed") {
    @Previewable @State var count = 21
    @Previewable @State var isEditing = true
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        isEditing: $isEditing
    )
    .padding()
}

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
    /// Whether the field is open, and how: while it is, Return sets the
    /// count, and what Return otherwise does waits.
    @Binding var entry: Entry
    @State private var typed = ""
    @State private var selection: TextSelection?
    /// Whether the field takes the keys itself: once it has the keyboard
    /// and its cursor is placed. Until then the keys behind it take the
    /// digits and Return, so none goes to the page or types over the
    /// digits that opened it.
    @State private var takesKeys = false
    @FocusState private var isFocused: Bool

    /// The field closed, or open and how it was opened.
    enum Entry: Equatable {
        /// The count shows as a field to click.
        case closed
        /// Opened by a click: the count is selected, to type over.
        case clicked
        /// Opened by digits pressed: the next types after them.
        case typing

        /// Whether the field is open.
        var isOpen: Bool { self != .closed }
    }

    var body: some View {
        Group {
            if entry.isOpen { field } else { button }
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
            .onExitCommand { entry = .closed }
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
                if count != Int(typed.trimmingCharacters(in: .whitespaces)) { entry = .closed }
            }
    }

    private var button: some View {
        Button {
            typed = "\(count)"
            takesKeys = false
            selection = nil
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

    /// The keys the field takes, until it types them itself: the first
    /// digit opens the field with it typed, each after it types on, and
    /// Return sets what was typed, so none goes to the page (where Return
    /// is a session's Clean) before the field shows.
    private var keysUntilFieldTypes: some View {
        Group {
            ForEach(0..<10, id: \.self) { digit in
                Button("Type \(digit)") { press(digit) }
                    .keyboardShortcut(
                        entry.isOpen && takesKeys
                            ? nil
                            : KeyboardShortcut(KeyEquivalent(Character("\(digit)")), modifiers: []))
            }
            Button("Set the Count", action: commit)
                .keyboardShortcut(
                    entry.isOpen && !takesKeys ? KeyboardShortcut(.return, modifiers: []) : nil)
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private func press(_ digit: Int) {
        if entry == .typing {
            typed += "\(digit)"
            return
        }
        if !entry.isOpen { takesKeys = false }
        typed = "\(digit)"
        selection = nil
        entry = .typing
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
        if entry == .typing { selection = TextSelection(insertionPoint: typed.endIndex) }
        takesKeys = true
    }

    /// Sets the typed count, if it is a whole number, within the range.
    private func commit() {
        guard entry.isOpen else { return }
        if let number = Int(typed.trimmingCharacters(in: .whitespaces)) {
            count = min(max(number, range.lowerBound), range.upperBound)
        }
        entry = .closed
    }
}

#Preview("A count to click") {
    @Previewable @State var count = 21
    @Previewable @State var entry = CountField.Entry.closed
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        entry: $entry
    )
    .padding()
}

#Preview("A count being typed") {
    @Previewable @State var count = 21
    @Previewable @State var entry = CountField.Entry.clicked
    CountField(
        title: "Clean changes", count: $count, range: 0...300, text: "\(count) clean changes",
        entry: $entry
    )
    .padding()
}

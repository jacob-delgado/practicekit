import AppKit
import SwiftUI

/// A Mac search field, AppKit's own: the magnifier inside it, a button that
/// clears it, and the search field's role for VoiceOver, where a rounded
/// text field beside a magnifier image had none of them. SwiftUI's
/// `searchable` places its field in a toolbar, which a sheet hasn't got.
/// Edit → Find… (⌘F) puts the keys in it (``FindCommand``).
struct SearchField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String
    /// Raised by one each time the keys should go to the field: a count,
    /// not a flag, so the request needs no resetting while views update.
    let focusRequests: Int

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.setAccessibilityLabel(prompt)
        field.identifier = NSUserInterfaceItemIdentifier(prompt)
        field.sendsSearchStringImmediately = true
        field.delegate = context.coordinator
        field.target = context.coordinator
        // The clear button sends the action without a text change.
        field.action = #selector(Coordinator.searched(_:))
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        context.coordinator.text = $text
        if field.stringValue != text { field.stringValue = text }
        if context.coordinator.focusRequestsMet != focusRequests {
            context.coordinator.focusRequestsMet = focusRequests
            field.window?.makeFirstResponder(field)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, focusRequestsMet: focusRequests)
    }

    /// Carries what is typed, or cleared, back to the binding.
    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var text: Binding<String>
        /// The focus requests already met: none at first, as the field
        /// never takes the keys by itself.
        var focusRequestsMet: Int

        init(text: Binding<String>, focusRequestsMet: Int) {
            self.text = text
            self.focusRequestsMet = focusRequestsMet
        }

        func controlTextDidChange(_ notification: Notification) {
            // AppKit tells a control's delegate on the main thread, which
            // the protocol, older than Swift's actors, doesn't say.
            MainActor.assumeIsolated {
                guard let field = notification.object as? NSSearchField else { return }
                text.wrappedValue = field.stringValue
            }
        }

        /// The field's action, which AppKit sends on the main thread.
        @MainActor @objc func searched(_ field: NSSearchField) {
            text.wrappedValue = field.stringValue
        }
    }
}

extension FocusedValues {
    /// Puts the keys in the search field of the sheet or window in front,
    /// for Edit → Find….
    @Entry var findInFront: FindInFront?
}

/// What Edit → Find… does in the sheet or window in front.
struct FindInFront {
    let find: () -> Void
}

/// Edit → Find… (⌘F), beside the other editing commands, for the search
/// field in front: every shortcut is in the menu bar. SwiftUI's own Edit
/// menu has no Find item unless the app adds `TextEditingCommands`, which
/// would bring a second Find… on ⌘F, so this is the only one.
struct FindCommand: Commands {
    @FocusedValue(\.findInFront) private var findInFront

    var body: some Commands {
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Find…") { findInFront?.find() }
                .keyboardShortcut("f", modifiers: .command)
                .disabled(findInFront == nil)
        }
    }
}

#Preview("Empty") {
    SearchField(prompt: "Search songs and sections", text: .constant(""), focusRequests: 0)
        .frame(width: 380)
        .padding()
}

#Preview("Searched") {
    SearchField(prompt: "Search songs and sections", text: .constant("chorus"), focusRequests: 0)
        .frame(width: 380)
        .padding()
}

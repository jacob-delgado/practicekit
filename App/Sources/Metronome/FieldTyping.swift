import AppKit
import SwiftUI

/// Whether a value's field (``TempoField``, ``CountField``) is open, and
/// how it was opened.
enum FieldEntry: Equatable {
    /// The value shows as a field to click.
    case closed
    /// Opened by a click: the value is selected, to type over.
    case clicked
    /// Opened by digits pressed: the next types after them.
    case typing

    /// Whether the field is open.
    var isOpen: Bool { self != .closed }

    /// How long a field focused may take to select all, as AppKit does on
    /// giving it the keyboard, before its selection is taken as it is.
    static let longestWaitForTheKeyboard = Duration.seconds(1)
}

/// What is typed in a value's field (``TempoField``, ``CountField``), and
/// where the next digit goes.
///
/// Until the field has the keyboard the page hears the digits and types
/// them here; once it has, the field types them itself. AppKit selects all
/// of a field as it gives it the keyboard, before SwiftUI says the field
/// is focused, and the next digit would type over those that opened it:
/// that select-all gives way at once to a cursor after them.
struct FieldTyping {
    var text: String
    var selection: TextSelection?
    /// Whether the field has yet to select all on taking the keyboard:
    /// until it has, a digit types as the field was opened, over all of it
    /// after a click and after the digits that opened it, and that select
    /// all, once it comes, gives way to a cursor after them.
    private var awaitsFocusSelectAll = true

    /// The field about to open on `text`.
    init(text: String = "") {
        self.text = text
    }

    /// Types `digits` as the field itself would, at its selection.
    mutating func type(_ digits: String, opened entry: FieldEntry) {
        let range = rangeToType(opened: entry)
        let offset = text.distance(from: text.startIndex, to: range.lowerBound) + digits.count
        text.replaceSubrange(range, with: digits)
        selection = TextSelection(insertionPoint: text.index(text.startIndex, offsetBy: offset))
    }

    /// Follows the field's selection, as it reports one: the select-all of
    /// a field taking the keyboard leaves the digits that opened it where
    /// they are, the field's cursor moved after them by
    /// `moveFieldCursorToEnd` before another key comes. From then on a digit
    /// types at the selection, the person's own.
    mutating func followSelection(opened entry: FieldEntry, moveFieldCursorToEnd: () -> Bool) {
        guard awaitsFocusSelectAll, selection?.selectsAll(of: text) == true else { return }
        if entry == .typing {
            // Selected all before the field had the keyboard: wait for focus's.
            guard moveFieldCursorToEnd() else { return }
            selection = TextSelection(insertionPoint: text.endIndex)
        }
        awaitsFocusSelectAll = false
    }

    /// The field has had the keyboard a while and never selected all: a
    /// digit types at its selection from now on.
    mutating func stopAwaitingFocusSelectAll() {
        awaitsFocusSelectAll = false
    }

    private func rangeToType(opened entry: FieldEntry) -> Range<String.Index> {
        let end = text.endIndex..<text.endIndex
        if awaitsFocusSelectAll {
            return entry == .clicked ? text.startIndex..<text.endIndex : end
        }
        if case .selection(let range)? = selection?.indices, range.upperBound <= text.endIndex {
            return range
        }
        return end
    }
}

/// The text view AppKit types into for whichever field has the keyboard.
@MainActor
enum FieldEditor {
    /// Puts the cursor after `text`, in the field that has the keyboard
    /// and reads it, at once: a field's `selection` reaches the field only
    /// after the page's next update, and a key may come first. False when
    /// no such field has the keyboard.
    static func moveCursorToEnd(of text: String) -> Bool {
        guard let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
            editor.isFieldEditor, editor.string == text
        else { return false }
        editor.setSelectedRange(NSRange(location: (text as NSString).length, length: 0))
        return true
    }
}

extension TextSelection {
    /// Whether it selects all of `text`, as focus does on giving a field
    /// the keyboard.
    func selectsAll(of text: String) -> Bool {
        guard case .selection(let range) = indices else { return false }
        return range == text.startIndex..<text.endIndex
    }
}

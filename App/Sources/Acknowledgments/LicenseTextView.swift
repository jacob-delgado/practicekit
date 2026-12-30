import AppKit
import SwiftUI

/// A component's words and licenses as AppKit's read-only text view shows
/// a document: Tab reaches it, Page Up and Page Down page through it, the
/// arrow keys and ⌘A and ⌘C work in it, VoiceOver reads it line by line,
/// and Edit › Find opens its find bar and steps through its matches
/// (``FindCommand``), through `finder`. SwiftUI's own find serves only a
/// `TextEditor`, which can't be read-only, and a `Text` in a `ScrollView`
/// takes none of those keys.
struct LicenseTextView: NSViewRepresentable {
    let text: String
    /// What VoiceOver calls the texts.
    let label: String
    /// What the Edit menu's Find items act through.
    let finder: LicenseTextFinder

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSTextView.scrollableTextView()
        scrollView.drawsBackground = false
        guard let textView = scrollView.documentView as? NSTextView else { return scrollView }
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.drawsBackground = false
        // The body's fixed-width face, as the NOTICE and the licenses are
        // wrapped and laid out for one.
        textView.font = .monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: 16, height: 12)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        if textView.string != text { textView.string = text }
        textView.setAccessibilityLabel(label)
        finder.textView = textView
    }
}

/// Opens a license text's find bar and steps through its matches, when
/// the Edit menu asks: from the command itself, never from a view update,
/// where taking first responder would move SwiftUI's focus in the middle
/// of the update.
@MainActor
final class LicenseTextFinder {
    /// The text view, once SwiftUI has made it; the view owns it.
    weak var textView: NSTextView?

    /// Edit › Find › Find…: the keys in the text, its find bar open.
    func showFindBar() {
        perform(.showFindInterface)
    }

    /// Edit › Find › Find Next.
    func findNext() {
        perform(.nextMatch)
    }

    /// Edit › Find › Find Previous.
    func findPrevious() {
        perform(.previousMatch)
    }

    /// Puts the keys in the text, as the Edit menu's Find items act where
    /// the keys are, and performs `action` there.
    private func perform(_ action: NSTextFinder.Action) {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
        let item = NSMenuItem()
        item.tag = action.rawValue
        textView.performTextFinderAction(item)
    }
}

#if DEBUG
    #Preview("A license", traits: .fixedLayout(width: 720, height: 360)) {
        LicenseTextView(
            text: .sampleLicense, label: "Widget's notice and licenses",
            finder: LicenseTextFinder())
    }

    #Preview("A license, dark", traits: .fixedLayout(width: 720, height: 360)) {
        LicenseTextView(
            text: .sampleLicense, label: "Widget's notice and licenses",
            finder: LicenseTextFinder()
        )
        .preferredColorScheme(.dark)
    }

    extension String {
        fileprivate static let sampleLicense = """
            Copyright (c) 2025 Acme. MIT License.
            Draws the widgets.


            MIT License

            Copyright (c) 2025 Acme

            Permission is hereby granted, free of charge, to any person obtaining a copy
            of this software and associated documentation files (the "Software"), to deal
            in the Software without restriction, including without limitation the rights
            to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
            copies of the Software, and to permit persons to whom the Software is
            furnished to do so, subject to the following conditions:

            The above copyright notice and this permission notice shall be included in all
            copies or substantial portions of the Software.
            """
    }
#endif

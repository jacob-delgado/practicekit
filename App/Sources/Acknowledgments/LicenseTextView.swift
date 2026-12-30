import AppKit
import SwiftUI

/// A component's words and licenses as AppKit's read-only text view shows
/// a document: Tab reaches it, Page Up and Page Down page through it, the
/// arrow keys and ⌘A and ⌘C work in it, VoiceOver reads it line by line,
/// and Edit › Find… (⌘F) opens its find bar (``FindCommand``). SwiftUI's
/// own find serves only a `TextEditor`, which can't be read-only, and a
/// `Text` in a `ScrollView` takes none of those keys.
struct LicenseTextView: NSViewRepresentable {
    let text: String
    /// What VoiceOver calls the texts.
    let label: String
    /// Raised by one each time the find bar should open: a count, not a
    /// flag, so the request needs no resetting while views update.
    let findRequests: Int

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
        if context.coordinator.findRequestsMet != findRequests {
            context.coordinator.findRequestsMet = findRequests
            textView.window?.makeFirstResponder(textView)
            let showFindBar = NSMenuItem()
            showFindBar.tag = NSTextFinder.Action.showFindInterface.rawValue
            textView.performTextFinderAction(showFindBar)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(findRequestsMet: findRequests)
    }

    /// The find requests already met: none at first, as the find bar
    /// never opens by itself.
    final class Coordinator {
        var findRequestsMet: Int

        init(findRequestsMet: Int) {
            self.findRequestsMet = findRequestsMet
        }
    }
}

#if DEBUG
    #Preview("A license", traits: .fixedLayout(width: 720, height: 360)) {
        LicenseTextView(
            text: .sampleLicense, label: "Widget's notice and licenses", findRequests: 0)
    }

    #Preview("A license, dark", traits: .fixedLayout(width: 720, height: 360)) {
        LicenseTextView(
            text: .sampleLicense, label: "Widget's notice and licenses", findRequests: 0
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

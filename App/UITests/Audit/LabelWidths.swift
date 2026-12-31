import AppKit
import XCTest

/// How wide a text's label is drawn, whole and its first word, in
/// points: what tells a text that leads with an icon from one that starts
/// with a short word, which the picture alone can't
/// (``WindowPicture/iconAndWords(in:label:)``).
struct LabelWidths: Equatable {
    /// The whole label's.
    let whole: CGFloat
    /// Its first word's.
    let firstWord: CGFloat

    init(whole: CGFloat, firstWord: CGFloat) {
        self.whole = whole
        self.firstWord = firstWord
    }

    /// `label`'s, in the font a sidebar row's text is drawn in, the
    /// system's at its own size: a sidebar set to a smaller size draws it
    /// narrower, and a leading mark is then held to the text's contrast
    /// (``isAllDrawn(within:)``).
    init(of label: String) {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let width = { (text: String) in
            NSAttributedString(string: text, attributes: [.font: font]).size().width
        }
        let first = label.split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
        self.init(whole: width(label), firstWord: width(first))
    }

    /// The widths of the words `element` shows: its label, or its value
    /// where its label is empty, as macOS gives a text's words as either,
    /// a sidebar row's name as its value; or, where it gives neither, as
    /// a sidebar's row and its cell don't, its text's within it, which
    /// the audit fails along with them.
    @MainActor
    init(ofTextIn element: any XCUIElementSnapshot) {
        self.init(of: Self.words(in: element))
    }

    /// The words `element` shows, or its first text's within it, a row's
    /// cell's among them; empty where none shows any.
    @MainActor
    private static func words(in element: any XCUIElementSnapshot) -> String {
        let own = element.label.isEmpty ? (element.value as? String ?? "") : element.label
        guard own.isEmpty else { return own }
        for child in element.children where [.staticText, .cell].contains(child.elementType) {
            let words = words(in: child)
            if !words.isEmpty { return words }
        }
        return ""
    }

    /// Whether the whole label is drawn within `rest` points, the span of
    /// a text's marks past its first: as wide, within half its first word,
    /// as its glyphs' ink is narrower than their advance. Only then is
    /// the first mark no word of the label, and may be an icon. Not where
    /// the label is empty, or wider than the rest, as where its words
    /// aren't known, a label says more than is drawn, or a sidebar set to
    /// a smaller size draws them narrower: nothing then shows the first
    /// mark isn't a short first word, and it is held to the text's
    /// contrast.
    func isAllDrawn(within rest: CGFloat) -> Bool {
        whole > 0 && rest >= whole - firstWord / 2
    }
}

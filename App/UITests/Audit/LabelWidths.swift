import AppKit

/// How wide a text's label is drawn, whole and its first word, in
/// points: what tells a text that starts with a short word from one that
/// leads with an icon, which the picture alone can't
/// (``WindowPicture/iconAndWords(in:label:)``).
struct LabelWidths {
    /// The whole label's.
    let whole: CGFloat
    /// Its first word's.
    let firstWord: CGFloat

    init(whole: CGFloat, firstWord: CGFloat) {
        self.whole = whole
        self.firstWord = firstWord
    }

    /// `label`'s, in the font a sidebar row's text is drawn in, the
    /// system's at its own size: a sidebar set to another size draws it
    /// wider or narrower, and a leading mark then reads as an icon.
    init(of label: String) {
        let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
        let width = { (text: String) in
            NSAttributedString(string: text, attributes: [.font: font]).size().width
        }
        let first = label.split(separator: " ", maxSplits: 1).first.map(String.init) ?? ""
        self.init(whole: width(label), firstWord: width(first))
    }

    /// Whether a mark `leading` points wide, drawn before the rest of a
    /// text, which spans `rest` points, is the label's first word: as
    /// wide as the word, within two points or a sixth of it, as its
    /// glyphs' ink is narrower than their advance, and the rest too
    /// narrow to hold the whole label, the first word wanting from it.
    /// An icon before the whole label isn't, nor one before a label cut
    /// short, unless the icon happens to be as wide as the first word.
    func isFirstWord(leading: CGFloat, rest: CGFloat) -> Bool {
        abs(leading - firstWord) <= max(2, firstWord / 6) && rest < whole - firstWord / 2
    }
}

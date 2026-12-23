import Foundation

extension Int {
    /// The count in words, "four", as a sentence says it: in American
    /// English whatever the Mac's language, as the app's sentences are,
    /// and in digits should the system have no words for it.
    public var spelledOut: String {
        let words = NumberFormatter()
        words.numberStyle = .spellOut
        words.locale = Locale(identifier: "en_US")
        return words.string(from: self as NSNumber) ?? "\(self)"
    }
}

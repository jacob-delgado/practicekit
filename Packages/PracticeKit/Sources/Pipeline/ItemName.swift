import Foundation

/// A name made from a song's title, which its file's tags set, as the
/// name of one item in a folder: never a path into another folder, never
/// hidden, and never too long for a Mac's disks.
enum ItemName {
    /// The most bytes of UTF-8 an item's name may take on a Mac's disks.
    static let maximumBytes = 255

    /// `text` as one item's name, in at most `maximumBytes` bytes: a "/"
    /// or ":" becomes "-", dots leading it go, and what is too long is
    /// shortened. Nil when nothing is left, as of "." or "..".
    static func safe(_ text: String, maximumBytes: Int = maximumBytes) -> String? {
        var safe = String(text.map { $0 == "/" || $0 == ":" ? "-" : $0 }.drop { $0 == "." })
        while !safe.isEmpty, safe.utf8.count > maximumBytes {
            safe.removeLast()
        }
        return safe.isEmpty ? nil : safe
    }

    /// `text` as one item's name (``safe(_:maximumBytes:)``), numbered as
    /// the Finder numbers a copy where `isTaken` says another item has
    /// it: the first free of it, "… 2", "… 3" and on, each shortened to
    /// fit its number. Nil when nothing is left of `text`.
    static func free(_ text: String, isTaken: (String) -> Bool) -> String? {
        for number in 1... {
            let suffix = number == 1 ? "" : " \(number)"
            guard let base = safe(text, maximumBytes: maximumBytes - suffix.utf8.count) else {
                return nil
            }
            if !isTaken(base + suffix) { return base + suffix }
        }
        return nil
    }
}

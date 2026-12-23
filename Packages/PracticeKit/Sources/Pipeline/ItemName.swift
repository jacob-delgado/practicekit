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
    /// fit its number in `maximumBytes`. Nil when nothing is left of
    /// `text`.
    static func free(
        _ text: String, maximumBytes: Int = maximumBytes, isTaken: (String) -> Bool
    ) -> String? {
        numbered(text, maximumBytes: maximumBytes).first { !isTaken($0) }
    }

    /// `text` as one item's name (``safe(_:maximumBytes:)``), then
    /// numbered as the Finder numbers a copy, "… 2", "… 3" and on, each
    /// shortened to fit its number in `maximumBytes`; none once nothing
    /// is left of `text`.
    static func numbered(_ text: String, maximumBytes: Int = maximumBytes) -> some Sequence<String>
    {
        (1...).lazy
            .map { number in
                let suffix = number == 1 ? "" : " \(number)"
                return safe(text, maximumBytes: maximumBytes - suffix.utf8.count).map {
                    $0 + suffix
                }
            }
            .prefix { $0 != nil }
            .compactMap(\.self)
    }
}

import Foundation

/// A size on disk as Finder says it, "672.8 MB", with its number and unit
/// held together: a line that breaks between them leaves "MB" alone at the
/// start of the next. Every size the app shows goes through it.
public struct FileSize: FormatStyle {
    /// A size, in Finder's measure.
    public init() {}

    /// `bytes` as Finder says it, its spaces ones a line doesn't break at.
    public func format(_ bytes: Int64) -> String {
        bytes.formatted(.byteCount(style: .file)).replacing(" ", with: "\u{00A0}")
    }
}

extension FormatStyle where Self == FileSize {
    /// A size on disk as Finder says it, held on one line.
    public static var fileSize: FileSize { FileSize() }
}

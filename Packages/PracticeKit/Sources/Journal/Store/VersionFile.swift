/// `journal.version`, beside the store: the journal's version and the
/// fingerprint of its shape, two lines of text, so a build tells a store
/// it can read from one it can't without opening it.
struct VersionFile: Equatable {
    let version: Int
    /// The fingerprint of the shape listing's layout lines
    /// (``JournalShape/fingerprint``).
    let shape: String

    init(version: Int, shape: String) {
        self.version = version
        self.shape = shape
    }

    /// The file as `text` holds it; nil unless it is the two lines.
    init?(_ text: String) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count == 3, lines[2].isEmpty,
            lines[0].hasPrefix("version "), let version = Int(lines[0].dropFirst("version ".count)),
            lines[1].hasPrefix("shape "), !lines[1].dropFirst("shape ".count).isEmpty
        else { return nil }
        self.init(version: version, shape: String(lines[1].dropFirst("shape ".count)))
    }

    /// The file's text.
    var text: String { "version \(version)\nshape \(shape)\n" }
}

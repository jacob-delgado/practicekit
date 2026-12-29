/// `journal.version`, beside the store: the journal's version, the
/// fingerprint of its shape and that of the raw values the build that
/// kept it last knows, a line each, so a build tells a store it can read
/// from one it can't without opening it, and one only it kept since from
/// one another build may have.
struct VersionFile: Equatable {
    let version: Int
    /// The fingerprint of the shape listing's layout lines
    /// (``JournalShape/fingerprint``).
    let shape: String
    /// The fingerprint of the raw values the build that wrote the file
    /// knows (``Journal/knownValuesFingerprint``); nil in a file that
    /// names none, as builds before it wrote.
    let values: String?

    init(version: Int, shape: String, values: String?) {
        self.version = version
        self.shape = shape
        self.values = values
    }

    /// The file as `text` holds it: its version's line, its shape's, then
    /// its values' or none; nil otherwise.
    init?(_ text: String) {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count == 3 || lines.count == 4, lines.last?.isEmpty == true,
            let version = Self.value(of: "version", in: lines[0]).flatMap({ Int($0) }),
            let shape = Self.value(of: "shape", in: lines[1])
        else { return nil }
        let values = lines.count == 4 ? Self.value(of: "values", in: lines[2]) : nil
        if lines.count == 4, values == nil { return nil }
        self.init(version: version, shape: shape, values: values)
    }

    /// The file's text.
    var text: String {
        "version \(version)\nshape \(shape)\n" + (values.map { "values \($0)\n" } ?? "")
    }

    /// What follows `name` and a space in `line`; nil for a line that
    /// isn't it, or names nothing.
    private static func value(of name: String, in line: Substring) -> String? {
        let prefix = "\(name) "
        guard line.hasPrefix(prefix), line.count > prefix.count else { return nil }
        return String(line.dropFirst(prefix.count))
    }
}

import Foundation

/// One component's lines in a NOTICE, read as `scripts/lib/notice.sh`
/// reads them for the gates and the SBOM: a line at the margin starting
/// "- " and a word starts it, "- <name> <version> (<note>)"; the indented
/// lines after it are about it, past a blank line too; and any other line
/// at the margin ends it. A line for programs is found by its words,
/// whatever its indent, and the license texts' paths as the gates'
/// `notice_license_paths` (`scripts/lib/notice.sh`) finds them.
/// `AcknowledgmentsTests` holds the two readings of the repository's
/// NOTICE alike.
struct NoticeBlock {
    /// Its first line, after the bullet.
    let heading: String
    /// The lines about it, as written, blank lines left out.
    private(set) var lines: [Substring] = []

    private static let license = "SPDX-License-Identifier: "
    private static let supplier = "Supplier: "
    private static let source = "Source: "
    private static let inTheApp = "In the app: "

    /// Each component's lines in `notice`, in order.
    static func blocks(in notice: String) -> [NoticeBlock] {
        var blocks: [NoticeBlock] = []
        var current: NoticeBlock?
        for line in notice.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("- "), let first = line.dropFirst(2).first, first != " " {
                current.map { blocks.append($0) }
                current = NoticeBlock(heading: String(line.dropFirst(2)))
            } else if line.allSatisfy(\.isWhitespace) {
                continue
            } else if line.first?.isWhitespace == true {
                current?.lines.append(line)
            } else {
                current.map { blocks.append($0) }
                current = nil
            }
        }
        current.map { blocks.append($0) }
        return blocks
    }

    /// The paths, inside the Licenses folder, of the license texts its
    /// lines name there ("Licenses/LAME/COPYING" gives "LAME/COPYING"),
    /// each once.
    var licensePaths: [String] {
        let text = ([heading] + lines.map { Self.words(of: $0) }).joined(separator: " ")
        var paths: [String] = []
        for match in text.matches(of: Self.licensePath) {
            let path = String(match.output.dropFirst("Licenses/".count))
            if !paths.contains(path) { paths.append(path) }
        }
        return paths
    }

    /// The component, with `licenseTexts` read from ``licensePaths``.
    func acknowledgment(licenseTexts: [String]) -> Acknowledgment {
        Acknowledgment(
            name: name, version: version, license: field(Self.license),
            source: URL(string: field(Self.source)), about: about, licenseTexts: licenseTexts)
    }

    /// A license text's path, as the gates' `notice_license_paths`
    /// finds it: a folder and a file, with any extensions.
    private static var licensePath: Regex<Substring> {
        /Licenses\/[A-Za-z0-9._-]+\/[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*/
    }

    /// Where the name ends: at the first space before a digit, the
    /// version's, or a parenthesis, the note's.
    private var nameEnd: String.Index {
        heading.firstRange(of: #/ [0-9(]/#)?.lowerBound ?? heading.endIndex
    }

    private var name: String { String(heading[..<nameEnd]) }

    private var version: String? {
        let rest = heading[nameEnd...].dropFirst()
        guard rest.first?.isNumber == true else { return nil }
        return String(rest.prefix { $0 != " " })
    }

    /// Its lines for a person: all but those naming its license texts'
    /// paths and the three a program reads, without the indent they all
    /// share, so a deeper one stays. Shown as written, paths in the
    /// repository too: it is a legal notice, and LAME's lines say where
    /// its source is and how to replace it.
    private var about: String {
        let forPrograms = [Self.license, Self.supplier, Self.source, Self.inTheApp]
        let forPeople = lines.filter { line in
            !forPrograms.contains { Self.words(of: line).hasPrefix($0) }
        }
        let indent = forPeople.map { $0.prefix(while: \.isWhitespace).count }.min() ?? 0
        return forPeople.map { $0.dropFirst(indent) }.joined(separator: "\n")
    }

    /// The last of its lines for programs starting `label`, after it, as
    /// notice.sh keeps the last; empty for none.
    private func field(_ label: String) -> String {
        lines.map { Self.words(of: $0) }.last { $0.hasPrefix(label) }
            .map { String($0.dropFirst(label.count)) } ?? ""
    }

    /// A line's words as notice.sh reads them: its indent dropped, a tab
    /// read as a space.
    private static func words(of line: Substring) -> String {
        String(line.drop(while: \.isWhitespace).replacing("\t", with: " "))
    }
}

import Foundation

/// One component's lines in a NOTICE, read as `scripts/lib/notice.sh`
/// reads them for the gates and the SBOM: a line at the margin starting
/// "- " and a word starts it, "- <name> <version> (<note>)"; the indented
/// lines after it are about it; and any other line ends it.
struct NoticeBlock {
    /// Its first line, after the bullet.
    let heading: String
    /// The lines about it, each without the indent all share.
    private(set) var lines: [String] = []

    private static let license = "SPDX-License-Identifier: "
    private static let supplier = "Supplier: "
    private static let source = "Source: "
    private static let inTheApp = "In the app: "

    /// Each component's lines in `notice`, in order.
    static func blocks(in notice: String) -> [NoticeBlock] {
        var blocks: [NoticeBlock] = []
        var current: NoticeBlock?
        for line in notice.split(separator: "\n", omittingEmptySubsequences: false) {
            if line.hasPrefix("- "), let first = line.dropFirst(2).first, !first.isWhitespace {
                current.map { blocks.append($0) }
                current = NoticeBlock(heading: String(line.dropFirst(2)))
            } else if line.first?.isWhitespace == true, current != nil {
                current?.lines.append(String(line.dropFirst(2)))
            } else {
                current.map { blocks.append($0) }
                current = nil
            }
        }
        current.map { blocks.append($0) }
        return blocks
    }

    /// The paths, inside the Licenses folder, of the license texts its
    /// lines name there ("Licenses/LAME/COPYING").
    var licensePaths: [String] {
        lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }
            .filter { $0.hasPrefix("Licenses/") }
            .map { word in
                String(word.dropFirst("Licenses/".count).trimmingSuffix { ".,;)".contains($0) })
            }
    }

    /// The component, with `licenseTexts` read from ``licensePaths``.
    func acknowledgement(licenseTexts: [String]) -> Acknowledgement {
        Acknowledgement(
            name: name, version: version, license: field(Self.license),
            supplier: field(Self.supplier), source: URL(string: field(Self.source)),
            about: about, licenseTexts: licenseTexts)
    }

    /// Where the name ends: at the first space before a digit, the
    /// version's, or a parenthesis, the note's.
    private var nameEnd: String.Index {
        heading.firstRange(of: /\s[0-9(]/)?.lowerBound ?? heading.endIndex
    }

    private var name: String { String(heading[..<nameEnd]) }

    private var version: String? {
        let rest = heading[nameEnd...].dropFirst()
        guard rest.first?.isNumber == true else { return nil }
        return String(rest.prefix { !$0.isWhitespace })
    }

    /// Its lines for a person: all but those naming its license texts'
    /// paths and the three a program reads.
    private var about: String {
        let forPrograms = [Self.license, Self.supplier, Self.source, Self.inTheApp]
        return lines.filter { line in !forPrograms.contains { line.hasPrefix($0) } }
            .joined(separator: "\n")
    }

    private func field(_ label: String) -> String {
        lines.first { $0.hasPrefix(label) }.map { String($0.dropFirst(label.count)) } ?? ""
    }
}

extension Substring {
    fileprivate func trimmingSuffix(while isTrimmed: (Character) -> Bool) -> Substring {
        var trimmed = self
        while let last = trimmed.last, isTrimmed(last) { trimmed = trimmed.dropLast() }
        return trimmed
    }
}

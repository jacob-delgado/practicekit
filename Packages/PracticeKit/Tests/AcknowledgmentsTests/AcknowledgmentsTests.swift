import Acknowledgments
import Foundation
import Testing

struct AcknowledgmentsTests {
    @Test func readsEachComponentTheNoticeListsInItsOrder() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let read = try Acknowledgments.read(from: licenses.url)

        // Assert
        #expect(read.components.map(\.name) == ["Widget", "Thing", "Big Model"])
        #expect(read.components.map(\.version) == ["2.0.0", "3.1", nil])
        #expect(read.components.map(\.title) == ["Widget 2.0.0", "Thing 3.1", "Big Model"])
    }

    @Test func readsTheLicenseAndSourceAProgramReads() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let thing = try #require(
            try Acknowledgments.read(from: licenses.url).components.dropFirst().first)

        // Assert
        #expect(thing.license == "LGPL-2.0-or-later AND LGPL-2.1-or-later")
        #expect(thing.source == URL(string: "https://downloads.example.org/thing/thing-3.1.tar.gz"))
    }

    @Test func keepsTheLinesAboutAComponentAsWrittenButThoseForPrograms() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let thing = try #require(
            try Acknowledgments.read(from: licenses.url).components.dropFirst().first)

        // Assert: unindented once, a deeper indent kept, the license's
        // paths and the three lines for programs left out
        #expect(
            thing.about == """
                Copyright (c) 1999 The Thing Project.
                Encodes things. Its changes, each dated:
                2026-12-24: one file replaced by
                  another.
                """)
    }

    @Test func readsTheFullTextOfEachLicenseNamedInTheApp() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let read = try Acknowledgments.read(from: licenses.url)

        // Assert
        #expect(
            read.components.map(\.licenseTexts) == [
                ["MIT License\n\nPermission is hereby granted.\n"],
                ["GNU LIBRARY GENERAL PUBLIC LICENSE\n", "GNU LESSER GENERAL PUBLIC LICENSE\n"],
                [],
            ])
    }

    @Test func readsTheLinesOfAComponentPastABlankLine() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try licenses.write(
            """
            - Widget 2.0.0
              Copyright (c) 2025 Acme.

              Draws the widgets.
              In the app: Licenses/Widget/LICENSE.
              SPDX-License-Identifier: MIT
              Supplier: Acme
              Source: https://github.com/acme/widget
            """, at: "NOTICE")

        // Act
        let widget = try #require(try Acknowledgments.read(from: licenses.url).components.first)

        // Assert: a blank line ends nothing, as the gates read it
        #expect(widget.license == "MIT")
        #expect(widget.source == URL(string: "https://github.com/acme/widget"))
        #expect(widget.about == "Copyright (c) 2025 Acme.\nDraws the widgets.")
        #expect(widget.licenseTexts == ["MIT License\n\nPermission is hereby granted.\n"])
    }

    @Test func readsTheLinesForProgramsWhateverTheirIndent() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try licenses.write(
            """
            - Widget 2.0.0
              Copyright (c) 2025 Acme.
                In the app: Licenses/Widget/LICENSE.
            \tSPDX-License-Identifier: MIT
               Supplier: Acme
            \t  Source: https://github.com/acme/widget
            """, at: "NOTICE")

        // Act
        let widget = try #require(try Acknowledgments.read(from: licenses.url).components.first)

        // Assert: found by their words, as the gates find them
        #expect(widget.license == "MIT")
        #expect(widget.source == URL(string: "https://github.com/acme/widget"))
        #expect(widget.about == "Copyright (c) 2025 Acme.")
        #expect(widget.licenseTexts == ["MIT License\n\nPermission is hereby granted.\n"])
    }

    /// The window reads the repository's own NOTICE as the gates and the
    /// SBOM read it (`scripts/lib/notice.sh`, and the license paths as
    /// `scripts/check-release-app.sh` finds them): each component's name,
    /// version, license, source and license texts alike. So a NOTICE the
    /// gates pass can't show a component in the window without its
    /// licenses.
    @Test func readsTheNoticeInTheRepositoryAsTheGatesDo() throws {
        // Arrange
        let gates = try GatesReading()
        try #require(!gates.components.isEmpty, "the gates read no component")
        let licenses = try LicensesFolder(
            notice: gates.notice, eachHoldingItsPath: gates.licensePaths)
        defer { licenses.remove() }

        // Act
        let read = try Acknowledgments.read(from: licenses.url)

        // Assert
        #expect(read.components.map(ComponentReading.init) == gates.components)
    }

    @Test func readsTheLicensesFolderInABundlesResources() throws {
        // Arrange
        let licenses = try LicensesFolder(inABundle: true)
        defer { licenses.remove() }
        let bundle = try #require(Bundle(url: licenses.bundle))

        // Act
        let read = try Acknowledgments.read(in: bundle)

        // Assert
        #expect(read.components.map(\.name) == ["Widget", "Thing", "Big Model"])
    }

    @Test func refusesABundleWithoutALicensesFolder() throws {
        // Arrange
        let licenses = try LicensesFolder(inABundle: true)
        defer { licenses.remove() }
        try FileManager.default.removeItem(at: licenses.url)
        let bundle = try #require(Bundle(url: licenses.bundle))

        // Act
        let error = #expect(throws: AcknowledgmentsError.self) {
            try Acknowledgments.read(in: bundle)
        }

        // Assert: the folder named where the app should hold it
        guard case .unreadable(let missing) = error else {
            Issue.record("\(String(describing: error)) names no folder")
            return
        }
        #expect(missing.lastPathComponent == "Licenses")
        #expect(
            missing.deletingLastPathComponent().resolvingSymlinksInPath().path()
                == licenses.url.deletingLastPathComponent().resolvingSymlinksInPath().path())
    }

    @Test func refusesAFolderWithoutANotice() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try FileManager.default.removeItem(at: licenses.url.appending(path: "NOTICE"))

        // Act & Assert
        #expect(throws: AcknowledgmentsError.unreadable(licenses.url.appending(path: "NOTICE"))) {
            try Acknowledgments.read(from: licenses.url)
        }
    }

    @Test func refusesALicenseTheNoticeNamesButTheAppLacks() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        let missing = licenses.url.appending(path: "Thing/LGPL-2.1.txt")
        try FileManager.default.removeItem(at: missing)

        // Act & Assert
        #expect(throws: AcknowledgmentsError.unreadable(missing)) {
            try Acknowledgments.read(from: licenses.url)
        }
    }

    @Test func refusesANoticeThatListsNoComponent() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try licenses.write("PracticeKit\nCopyright (c) 2026 Someone\n", at: "NOTICE")

        // Act & Assert
        #expect(throws: AcknowledgmentsError.noComponents) {
            try Acknowledgments.read(from: licenses.url)
        }
    }
}

/// A Licenses folder as the app holds one: a NOTICE listing a package, a
/// library under two licenses, and a model with no license text in the
/// app, and the texts it names.
private struct LicensesFolder {
    let url: URL
    private let root: URL

    /// The app around the folder, in a bundle's layout when asked for.
    let bundle: URL

    /// A folder as the app holds one, in an app's Contents/Resources when
    /// `inABundle`.
    init(inABundle: Bool = false) throws {
        root = Self.newRoot()
        bundle = root.appending(path: "Widget.app", directoryHint: .isDirectory)
        url =
            inABundle
            ? bundle.appending(path: "Contents/Resources/Licenses", directoryHint: .isDirectory)
            : root.appending(path: "Licenses", directoryHint: .isDirectory)
        try write(Self.notice, at: "NOTICE")
        try write("MIT License\n\nPermission is hereby granted.\n", at: "Widget/LICENSE")
        try write("GNU LIBRARY GENERAL PUBLIC LICENSE\n", at: "Thing/COPYING")
        try write("GNU LESSER GENERAL PUBLIC LICENSE\n", at: "Thing/LGPL-2.1.txt")
        if inABundle {
            try Data(Self.infoPlist.utf8).write(to: bundle.appending(path: "Contents/Info.plist"))
        }
    }

    /// A folder holding `notice`, and a text at each of `paths`
    /// ("Licenses/LAME/COPYING") whose words are its path, so a reading
    /// of the texts tells which were read.
    init(notice: String, eachHoldingItsPath paths: [String]) throws {
        root = Self.newRoot()
        bundle = root
        url = root.appending(path: "Licenses", directoryHint: .isDirectory)
        try write(notice, at: "NOTICE")
        for path in paths { try write(path, at: String(path.dropFirst("Licenses/".count))) }
    }

    private static func newRoot() -> URL {
        FileManager.default.temporaryDirectory.appending(
            path: "AcknowledgmentsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    func write(_ contents: String, at relativePath: String) throws {
        let file = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: file)
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    private static let infoPlist = """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" \
        "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0"><dict>
        <key>CFBundleIdentifier</key><string>org.example.widget</string>
        <key>CFBundlePackageType</key><string>APPL</string>
        </dict></plist>
        """

    private static let notice = """
        PracticeKit
        Copyright (c) 2026 Someone
        Licensed under the MIT License (see LICENSE).

        Each component starts a line of its own, "- <name> <version>".

        - Widget 2.0.0 (acme/widget)
          Copyright (c) 2025 Acme. MIT License.
          In the app: Licenses/Widget/LICENSE.
          SPDX-License-Identifier: MIT
          Supplier: Acme
          Source: https://github.com/acme/widget

        - Thing 3.1 (thing.example.org)
          Copyright (c) 1999 The Thing Project.
          Encodes things. Its changes, each dated:
          2026-12-24: one file replaced by
            another.
          In the app: Licenses/Thing/COPYING and Licenses/Thing/LGPL-2.1.txt.
          SPDX-License-Identifier: LGPL-2.0-or-later AND LGPL-2.1-or-later
          Supplier: Thing Project
          Source: https://downloads.example.org/thing/thing-3.1.tar.gz

        Models downloaded at run time:

        - Big Model (big_ft)
          Downloaded once, with your consent.
          SPDX-License-Identifier: Apache-2.0
          Supplier: Acme
          Source: https://huggingface.co/acme/big-model

        """
}

/// What a reader takes from one component: its name, version (empty for
/// none), license, source, and the paths of its license texts.
private struct ComponentReading: Equatable, CustomStringConvertible {
    let name: String
    let version: String
    let license: String
    let source: String
    let licensePaths: [String]

    init(name: String, version: String, license: String, source: String, licensePaths: [String]) {
        self.name = name
        self.version = version
        self.license = license
        self.source = source
        self.licensePaths = licensePaths
    }

    /// The window's reading, from a folder whose texts each hold their
    /// path (`LicensesFolder(notice:eachHoldingItsPath:)`).
    init(_ component: Acknowledgment) {
        self.init(
            name: component.name, version: component.version ?? "", license: component.license,
            source: component.source?.absoluteString ?? "", licensePaths: component.licenseTexts)
    }

    var description: String {
        "\(name) \(version) [\(license)] \(source) \(licensePaths)"
    }
}

/// The repository's NOTICE, as the gates read it.
private struct GatesReading {
    let notice: String
    let components: [ComponentReading]

    /// Every license path the gates read in it.
    var licensePaths: [String] { components.flatMap(\.licensePaths) }

    init(file: StaticString = #filePath) throws {
        let root = URL(filePath: "\(file)").deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        notice = try String(contentsOf: root.appending(path: "NOTICE"), encoding: .utf8)
        components = try Self.run(Self.reading, in: root)
            .split(separator: "\n")
            .map { line in
                let fields = line.split(separator: "\u{1F}", omittingEmptySubsequences: false)
                    .map(String.init)
                return ComponentReading(
                    name: fields[0], version: fields[1], license: fields[2], source: fields[3],
                    licensePaths: fields[4].split(separator: " ").map(String.init))
            }
    }

    /// Each component as `notice_components` gives it, and the license
    /// paths in its lines as check-release-app.sh finds them in the
    /// NOTICE, one line a component.
    private static let reading = #"""
        source scripts/lib/notice.sh
        notice_components NOTICE | while IFS=$'\037' read -r name version note license supplier source text; do
          paths=$({ grep -o -E 'Licenses/[A-Za-z0-9._-]+/[A-Za-z0-9_-]+([.][A-Za-z0-9_-]+)*' <<<"${text}" || true; } | awk '!seen[$0]++' | paste -s -d ' ' -)
          printf '%s\037%s\037%s\037%s\037%s\n' "${name}" "${version}" "${license}" "${source}" "${paths}"
        done
        """#

    private static func run(_ script: String, in folder: URL) throws -> String {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/bash")
        process.arguments = ["-e", "-o", "pipefail", "-c", script]
        process.currentDirectoryURL = folder
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let read = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "the gates' reader failed")
        return try #require(String(bytes: read, encoding: .utf8), "the gates' reading is UTF-8")
    }
}

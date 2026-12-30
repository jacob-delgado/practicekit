import Acknowledgements
import Foundation
import Testing

struct AcknowledgementsTests {
    @Test func readsEachComponentTheNoticeListsInItsOrder() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let read = try Acknowledgements.read(from: licenses.url)

        // Assert
        #expect(read.components.map(\.name) == ["Widget", "Thing", "Big Model"])
        #expect(read.components.map(\.version) == ["2.0.0", "3.1", nil])
        #expect(read.components.map(\.title) == ["Widget 2.0.0", "Thing 3.1", "Big Model"])
    }

    @Test func readsTheLicenseSupplierAndSourceAProgramReads() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let thing = try #require(
            try Acknowledgements.read(from: licenses.url).components.dropFirst().first)

        // Assert
        #expect(thing.license == "LGPL-2.0-or-later AND LGPL-2.1-or-later")
        #expect(thing.supplier == "Thing Project")
        #expect(thing.source == URL(string: "https://downloads.example.org/thing/thing-3.1.tar.gz"))
    }

    @Test func keepsTheLinesAboutAComponentAsWrittenButThoseForPrograms() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }

        // Act
        let thing = try #require(
            try Acknowledgements.read(from: licenses.url).components.dropFirst().first)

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
        let read = try Acknowledgements.read(from: licenses.url)

        // Assert
        #expect(
            read.components.map(\.licenseTexts) == [
                ["MIT License\n\nPermission is hereby granted.\n"],
                ["GNU LIBRARY GENERAL PUBLIC LICENSE\n", "GNU LESSER GENERAL PUBLIC LICENSE\n"],
                [],
            ])
    }

    @Test func refusesAFolderWithoutANotice() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try FileManager.default.removeItem(at: licenses.url.appending(path: "NOTICE"))

        // Act & Assert
        #expect(throws: AcknowledgementsError.unreadable(licenses.url.appending(path: "NOTICE"))) {
            try Acknowledgements.read(from: licenses.url)
        }
    }

    @Test func refusesALicenseTheNoticeNamesButTheAppLacks() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        let missing = licenses.url.appending(path: "Thing/LGPL-2.1.txt")
        try FileManager.default.removeItem(at: missing)

        // Act & Assert
        #expect(throws: AcknowledgementsError.unreadable(missing)) {
            try Acknowledgements.read(from: licenses.url)
        }
    }

    @Test func refusesANoticeThatListsNoComponent() throws {
        // Arrange
        let licenses = try LicensesFolder()
        defer { licenses.remove() }
        try licenses.write("PracticeKit\nCopyright (c) 2026 Someone\n", at: "NOTICE")

        // Act & Assert
        #expect(throws: AcknowledgementsError.noComponents) {
            try Acknowledgements.read(from: licenses.url)
        }
    }
}

/// A Licenses folder as the app holds one: a NOTICE listing a package, a
/// library under two licenses, and a model with no license text in the
/// app, and the texts it names.
private struct LicensesFolder {
    let url: URL
    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appending(
                path: "AcknowledgementsTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        url = root.appending(path: "Licenses", directoryHint: .isDirectory)
        try write(Self.notice, at: "NOTICE")
        try write("MIT License\n\nPermission is hereby granted.\n", at: "Widget/LICENSE")
        try write("GNU LIBRARY GENERAL PUBLIC LICENSE\n", at: "Thing/COPYING")
        try write("GNU LESSER GENERAL PUBLIC LICENSE\n", at: "Thing/LGPL-2.1.txt")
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

import Foundation

/// A component PracticeKit ships or downloads, as its NOTICE lists it.
public struct Acknowledgement: Identifiable, Hashable, Sendable {
    /// Its name.
    public let name: String
    /// Its version, when the NOTICE gives one.
    public let version: String?
    /// Its license, as an SPDX expression.
    public let license: String
    /// Who supplies it.
    public let supplier: String
    /// Where its source is.
    public let source: URL?
    /// What the NOTICE says of it, line by line as written: its copyright,
    /// its license and what it does in the app.
    public let about: String
    /// The full text of each of its licenses the app holds; none for a
    /// component the app downloads.
    public let licenseTexts: [String]

    /// A component named `name`, at `version`, under `license`, from
    /// `supplier`, whose source is at `source`, with what the NOTICE says
    /// of it and the texts of its licenses.
    public init(
        name: String, version: String?, license: String, supplier: String, source: URL?,
        about: String, licenseTexts: [String]
    ) {
        self.name = name
        self.version = version
        self.license = license
        self.supplier = supplier
        self.source = source
        self.about = about
        self.licenseTexts = licenseTexts
    }

    /// Its name, which the NOTICE gives once.
    public var id: String { name }

    /// Its name and version, as a heading.
    public var title: String { version.map { "\(name) \($0)" } ?? name }
}

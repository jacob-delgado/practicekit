import Foundation

/// The third-party components PracticeKit ships or downloads, as the
/// NOTICE in the app's Contents/Resources/Licenses lists them, with the
/// full text of each license it names there.
public struct Acknowledgments: Hashable, Sendable {
    /// Each component, in the NOTICE's order.
    public let components: [Acknowledgment]

    /// Acknowledgments of `components`.
    public init(components: [Acknowledgment]) {
        self.components = components
    }

    /// Reads the Licenses folder in `bundle`'s resources, where the app's
    /// build copies the NOTICE and the license texts.
    ///
    /// Throws ``AcknowledgmentsError/unreadable(_:)``, naming where the
    /// folder should be, for a bundle without one, and as
    /// ``read(from:)`` does.
    public static func read(in bundle: Bundle) throws -> Acknowledgments {
        guard let licenses = bundle.url(forResource: "Licenses", withExtension: nil) else {
            throw AcknowledgmentsError.unreadable(
                (bundle.resourceURL ?? bundle.bundleURL)
                    .appending(path: "Licenses", directoryHint: .isDirectory))
        }
        return try read(from: licenses)
    }

    /// Reads the NOTICE in `licenses`, a Licenses folder as the app holds
    /// one, and each license text it names in that folder.
    ///
    /// Throws ``AcknowledgmentsError/unreadable(_:)`` for the NOTICE or a
    /// license text the folder lacks or can't give as UTF-8, and
    /// ``AcknowledgmentsError/noComponents`` for a NOTICE that lists none.
    public static func read(from licenses: URL) throws -> Acknowledgments {
        let notice = try text(at: licenses.appending(path: "NOTICE"))
        let blocks = NoticeBlock.blocks(in: notice)
        guard !blocks.isEmpty else { throw AcknowledgmentsError.noComponents }
        return Acknowledgments(
            components: try blocks.map { block in
                block.acknowledgment(
                    licenseTexts: try block.licensePaths.map {
                        try text(at: licenses.appending(path: $0))
                    })
            })
    }

    private static func text(at file: URL) throws -> String {
        do {
            return try String(contentsOf: file, encoding: .utf8)
        } catch {
            throw AcknowledgmentsError.unreadable(file)
        }
    }
}

/// Why the acknowledgments couldn't be read: a copy of the app missing
/// what its build puts in it.
public enum AcknowledgmentsError: Error, Hashable, Sendable {
    /// The file at this address, which the app should hold, couldn't be
    /// read.
    case unreadable(URL)
    /// The NOTICE lists no component.
    case noComponents
}

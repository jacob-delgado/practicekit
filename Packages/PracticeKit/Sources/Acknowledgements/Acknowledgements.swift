import Foundation

/// The third-party components PracticeKit ships or downloads, as the
/// NOTICE in the app's Contents/Resources/Licenses lists them, with the
/// full text of each license it names there.
public struct Acknowledgements: Hashable, Sendable {
    /// Each component, in the NOTICE's order.
    public let components: [Acknowledgement]

    /// Acknowledgements of `components`.
    public init(components: [Acknowledgement]) {
        self.components = components
    }

    /// Reads the NOTICE in `licenses`, a Licenses folder as the app holds
    /// one, and each license text it names in that folder.
    ///
    /// Throws ``AcknowledgementsError/unreadable(_:)`` for the NOTICE or a
    /// license text the folder lacks or can't give as UTF-8, and
    /// ``AcknowledgementsError/noComponents`` for a NOTICE that lists none.
    public static func read(from licenses: URL) throws -> Acknowledgements {
        let notice = try text(at: licenses.appending(path: "NOTICE"))
        let blocks = NoticeBlock.blocks(in: notice)
        guard !blocks.isEmpty else { throw AcknowledgementsError.noComponents }
        return Acknowledgements(
            components: try blocks.map { block in
                block.acknowledgement(
                    licenseTexts: try block.licensePaths.map {
                        try text(at: licenses.appending(path: $0))
                    })
            })
    }

    private static func text(at file: URL) throws -> String {
        do {
            return try String(contentsOf: file, encoding: .utf8)
        } catch {
            throw AcknowledgementsError.unreadable(file)
        }
    }
}

/// Why the acknowledgements couldn't be read: a copy of the app missing
/// what its build puts in it.
public enum AcknowledgementsError: Error, Hashable, Sendable {
    /// The file at this address, which the app should hold, couldn't be
    /// read.
    case unreadable(URL)
    /// The NOTICE lists no component.
    case noComponents
}

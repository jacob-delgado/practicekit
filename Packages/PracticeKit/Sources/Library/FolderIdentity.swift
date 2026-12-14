import Foundation

/// A folder as the file system knows it, not by its name: a folder moved
/// to the Trash and another made under its name since are two, so what
/// was chosen from a list read before is never done to the other.
public struct FolderIdentity: Equatable, Sendable {
    private let volume: Int
    private let file: Int

    /// Why a folder's identity couldn't be read.
    public enum Failure: Error, Equatable {
        /// The file system gave none: not a folder on a disk, say.
        case notGiven
    }

    /// The folder at `url`, as it is now. Throws if it can't be read, or
    /// ``Failure/notGiven``.
    public init(of url: URL) throws {
        let attributes = try FileManager.default.attributesOfItem(
            atPath: url.path(percentEncoded: false))
        guard let volume = attributes[.systemNumber] as? Int,
            let file = attributes[.systemFileNumber] as? Int
        else { throw Failure.notGiven }
        self.volume = volume
        self.file = file
    }
}

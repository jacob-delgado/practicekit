import Foundation
import Library

/// Whether the songs waiting to import fit in the space free on the
/// library's disk, with what is still to come of the instrument
/// separator's download when it comes onto that disk: said only when
/// they don't.
public struct ImportSpace: Equatable, Sendable {
    /// About how many bytes the songs waiting to import take.
    public var songs: Int64
    /// How many bytes of the separator's download are still to come onto
    /// the library's disk: none once it is in, or when it goes onto
    /// another.
    public var separator: Int64
    /// The space free on the library's disk, as last measured; nil when
    /// the disk won't say.
    public var measured: Measured?

    /// The bytes free on the library's disk when they were measured,
    /// how many of the separator's download were still to come onto it
    /// then, and which disk it is, measured together: what has come since
    /// is out of the space free, and a shortage names the disk it is on.
    public struct Measured: Equatable, Sendable {
        /// The bytes free.
        public var free: Int64
        /// The bytes of the separator's download still to come onto the
        /// library's disk then.
        public var separatorToCome: Int64
        /// The library's disk; nil when it won't say which it is.
        public var disk: LibraryLocation.Disk?

        /// `free` bytes on `disk`, with `separatorToCome` still to come.
        public init(free: Int64, separatorToCome: Int64, on disk: LibraryLocation.Disk?) {
            self.free = free
            self.separatorToCome = separatorToCome
            self.disk = disk
        }
    }

    /// The bytes free now, as measured less what the separator's
    /// download brought since; nil when the disk won't say.
    private var free: Int64? {
        guard let measured else { return nil }
        let downloadedSince = max(0, measured.separatorToCome - separator)
        return max(0, measured.free - downloadedSince)
    }

    /// The space `songs` and `separator` need, against what was free as
    /// `measured`.
    public init(songs: Int64, separator: Int64, measured: Measured?) {
        self.songs = songs
        self.separator = separator
        self.measured = measured
    }

    /// What is short, and where, and what to do; nil when they fit, when
    /// nothing waits, or when the free space is unknown.
    public var shortage: String? {
        guard songs > 0, let free, songs + separator > free else { return nil }
        let separatorToo =
            separator > 0
            ? ", and the instrument separator's download \(separator.formatted(.fileSize)) more"
            : ""
        return "These songs need about \(songs.formatted(.fileSize))\(separatorToo), but only "
            + "\(free.formatted(.fileSize)) is free \(whereFreed), or import fewer songs at a "
            + "time."
    }

    /// The disk short of space, and what frees space on it: a file put in
    /// the Trash frees none until the Trash is emptied.
    private var whereFreed: String {
        switch measured?.disk {
        case .startup:
            "on this Mac. Move files you don't need to the Trash and empty the Trash"
        case .other(let name, _):
            "on “\(name)”, where your library is. Move files you don't need from it to the "
                + "Trash and empty the Trash"
        case nil:
            "on your library's disk. Move files you don't need from it to the Trash and empty "
                + "the Trash"
        }
    }
}

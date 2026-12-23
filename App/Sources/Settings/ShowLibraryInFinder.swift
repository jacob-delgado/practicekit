import AppKit
import Library

extension NSWorkspace {
    /// Shows the library in Finder as `shown` says: its folder selected
    /// in the one holding it, or, where it isn't there, the nearest
    /// folder above it opened, so its contents show without the library.
    func show(_ shown: LibraryLocation.InFinder) {
        switch shown {
        case .select(let folder): activateFileViewerSelecting([folder])
        case .open(let nearest): open(nearest)
        }
    }
}

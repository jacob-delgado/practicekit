import Foundation

extension FileManager {
    /// Removes the working file or folder at `url`, as an import or export
    /// ends, if it is still there. What the import or export did is what
    /// is said: a working file moved into place is gone already, and one
    /// that can't be removed is left hidden, its name starting with a dot,
    /// and is part of nothing the person sees.
    func removeWorkingItem(at url: URL) {
        do {
            try removeItem(at: url)
        } catch {
            // Gone already, or left hidden: see above.
        }
    }
}

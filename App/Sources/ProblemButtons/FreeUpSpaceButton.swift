import AppKit
import Library
import SwiftUI

/// Opens where space is freed on a full drive: Storage settings, which
/// opens on the startup disk and frees space there alone, or, for another
/// drive, which it shows only as a bar under All Volumes… and macOS has no
/// public way to open it on, the drive in Finder, named, where its files
/// can be put in the Trash. A drive that won't say which it is gets
/// Storage settings, as most libraries are on the Mac itself.
struct FreeUpSpaceButton: View {
    /// The drive that's full.
    let disk: LibraryLocation.Disk?

    var body: some View {
        Button(Self.title(disk)) { Self.open(disk) }
    }

    /// "Open Storage Settings", or "Open “Backup” in Finder".
    static func title(_ disk: LibraryLocation.Disk?) -> String {
        switch disk {
        case .other(let name, _): "Open “\(name)” in Finder"
        case .startup, nil: "Open Storage Settings"
        }
    }

    /// Opens where space on `disk` is freed.
    static func open(_ disk: LibraryLocation.Disk?) {
        switch disk {
        case .other(_, let top): NSWorkspace.shared.open(top)
        case .startup, nil:
            guard let storage = URL(string: "x-apple.systempreferences:com.apple.settings.Storage")
            else { return }
            NSWorkspace.shared.open(storage)
        }
    }
}

#Preview("The Mac's own disk, and another") {
    VStack(alignment: .leading) {
        FreeUpSpaceButton(disk: .startup)
        FreeUpSpaceButton(
            disk: .other(
                named: "Backup", at: URL(filePath: "/Volumes/Backup", directoryHint: .isDirectory)))
    }
    .padding()
}

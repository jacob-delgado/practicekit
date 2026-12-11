import AppKit
import SwiftUI

/// Opens System Settings at Sound's output, the place to fix a Mac whose
/// sound output won't start: the action beside every problem that says so.
struct SoundSettingsButton: View {
    var body: some View {
        Button("Open Sound Settings…", action: Self.open)
    }

    /// Opens System Settings at Sound's output.
    static func open() {
        guard
            let output = URL(string: "x-apple.systempreferences:com.apple.preference.sound?output")
        else { return }
        NSWorkspace.shared.open(output)
    }
}

#Preview("Open Sound Settings") {
    SoundSettingsButton().padding()
}

import SwiftUI

extension FocusedValues {
    /// The window in front's rigs, for the Rig menu.
    @Entry var rigs: PlayModel?
}

/// The Rig menu: each rig, and stepping through them, with shortcuts (HIG:
/// "The menu bar"). Footswitches assigned to these actions do the same.
struct RigCommands: Commands {
    @FocusedValue(\.rigs) private var rigs

    var body: some Commands {
        CommandMenu("Rig") {
            ForEach(0..<4, id: \.self) { slot in
                Button("Rig \(PlayModel.slotNames[slot])") { rigs?.slot = slot }
                    .keyboardShortcut(
                        KeyEquivalent(Character("\(slot + 1)")), modifiers: [.command, .option])
            }
            Divider()
            Button("Previous Rig") { rigs?.step(by: -1) }
                .keyboardShortcut("[", modifiers: [.command, .option])
            Button("Next Rig") { rigs?.step(by: 1) }
                .keyboardShortcut("]", modifiers: [.command, .option])
        }
    }
}

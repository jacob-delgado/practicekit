import AudioEngine
import SwiftUI

/// The guitar's input, as Settings › General › Guitar input chooses it,
/// shown too where the guitar is heard (the Tuner, Play's amp), so a
/// tuner that hears nothing shows the input it listens to beside it.
/// Offered only for a sound input with more than one (`inputCount`),
/// which the screen showing it reads as it appears (``countInputs()``).
struct GuitarInputPicker: View {
    /// How many inputs the sound input chosen in System Settings has;
    /// nil with none.
    let inputCount: Int?
    @AppStorage(AppSettings.guitarInput, store: AppSettings.store) private var guitarInput =
        InputChannel.first

    var body: some View {
        if (inputCount ?? 0) > 1 {
            // Segments, as in Settings: a pop-up fails the audit
            // (App/CLAUDE.md, *Accessibility is enforced*).
            Picker("Guitar input", selection: $guitarInput) { GuitarInputChoices() }
                .pickerStyle(.segmented)
                .fixedSize()
                .help("The input your guitar is plugged into, as in Settings › General")
        }
    }

    /// How many inputs the sound input chosen in System Settings has, as
    /// a screen showing the picker appears: under UI test, the two of an
    /// interface when the test asks for one; in a preview, none, as a
    /// preview reads no device, but where it gives a count of its own.
    static func countInputs() -> Int? {
        #if DEBUG
            if UITestLibrary.inputHasTwo { return 2 }
            if AppEntry.hostsPreviews { return nil }
        #endif
        return LiveInput.chosenInputCount
    }
}

/// The inputs to choose from, as Settings and the screens beside the
/// guitar list them: each of an interface's first two, and the two
/// together, a stereo pedal's or modeler's left and right. Segments are
/// as wide as the widest, so the pair's name is short: "Inputs 1 & 2
/// (stereo)" made the control wider than Play's narrowest window.
struct GuitarInputChoices: View {
    var body: some View {
        Text("Input 1").tag(InputChannel.single(0))
        Text("Input 2").tag(InputChannel.single(1))
        Text("Stereo 1 & 2").tag(InputChannel.stereoPair)
    }
}

#Preview("Two inputs, light and dark") {
    VStack(spacing: 16) {
        GuitarInputPicker(inputCount: 2)
        GuitarInputPicker(inputCount: 2).preferredColorScheme(.dark)
        // One input: nothing to choose, nothing shown.
        GuitarInputPicker(inputCount: 1)
    }
    .padding(24)
}

import AudioEngine
import SwiftUI

/// The guitar's input, as Settings › General › Guitar input chooses it,
/// shown too where the guitar is heard (the Tuner, Play's amp), so a
/// tuner that hears nothing shows the input it listens to beside it.
/// Offered only for a sound input with more than one, as the app's
/// ``ChosenInput`` reads it, again as an interface is plugged in; a view
/// without one, a preview's, offers none.
struct GuitarInputPicker: View {
    @Environment(ChosenInput.self) private var chosenInput: ChosenInput?
    @AppStorage(AppSettings.guitarInput, store: AppSettings.store) private var guitarInput =
        InputChannel.first

    var body: some View {
        if chosenInput?.offersAChoice == true {
            // Segments, as in Settings: a pop-up fails the audit
            // (App/CLAUDE.md, *Accessibility is enforced*).
            Picker("Guitar input", selection: $guitarInput) { GuitarInputChoices() }
                .pickerStyle(.segmented)
                .fixedSize()
                .help(Self.help)
        }
    }

}

extension GuitarInputPicker {
    /// What the choice is for, the pair's above all: a stereo pedal's two
    /// sides, never a guitar and a microphone, which it would mix.
    static let help = "Your guitar's input, or Stereo Pedal for a stereo pedal or modeler in both"
}

extension ChosenInput {
    /// The app's: the Mac's input, but under UI test the two inputs of an
    /// interface when the test asks for one.
    static func forApp() -> ChosenInput {
        #if DEBUG
            if UITestLibrary.inputHasTwo { return .aTwoInputInterface }
        #endif
        return ChosenInput()
    }

    /// A two-input interface, for a preview or a UI test.
    static var aTwoInputInterface: ChosenInput {
        ChosenInput(fixed: .init(name: "USB Audio Interface", inputCount: 2))
    }

    /// Whether the input has more than one to choose from.
    var offersAChoice: Bool { (reading.inputCount ?? 0) > 1 }
}

/// The inputs to choose from, as Settings and the screens beside the
/// guitar list them: each of an interface's first two, and the two
/// together, a stereo pedal's or modeler's left and right. The pair is
/// named for who it's for, as My Pedal's Sound is: "Stereo 1 & 2" read
/// as the better choice to a person with no pedal, who would mix a
/// microphone in input 2 into the guitar. Segments are as wide as the
/// widest, so its name is short enough for Play's narrowest window.
struct GuitarInputChoices: View {
    var body: some View {
        Text("Input 1").tag(InputChannel.single(0))
        Text("Input 2").tag(InputChannel.single(1))
        Text("Stereo Pedal").tag(InputChannel.stereoPair)
    }
}

#Preview("Two inputs, light and dark") {
    VStack(spacing: 0) {
        ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
            GuitarInputPicker()
                .padding(24)
                .background(.background)
                .environment(\.colorScheme, scheme)
        }
        // One input: nothing to choose, nothing shown.
        GuitarInputPicker()
            .environment(ChosenInput(fixed: .init(name: "Microphone", inputCount: 1)))
    }
    .environment(ChosenInput.aTwoInputInterface)
}

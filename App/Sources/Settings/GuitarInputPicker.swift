import AudioEngine
import Journal
import PracticeVocabulary
import SwiftUI

/// The guitar's input, as Settings › General › Guitar input chooses it,
/// shown too where the guitar is heard (the Tuner, Play's amp), so a
/// tuner that hears nothing shows the input it listens to beside it.
/// Offered only for a sound input with more than one, as the app's
/// ``MacInput`` reads it, again as an interface is plugged in; a view
/// without one, a preview's, offers none. The choice is the person
/// practicing's, unavailable while no journal is open to keep it in.
struct GuitarInputPicker: View {
    @Environment(MacInput.self) private var macInput: MacInput?
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?

    var body: some View {
        if macInput?.reading.offersAChoice == true, let preferences {
            // Segments, as in Settings: a pop-up fails the audit
            // (App/CLAUDE.md, *Accessibility is enforced*).
            Picker(
                "Guitar input",
                selection: Binding(
                    get: { preferences.guitarInput },
                    set: { preferences.set(\.guitarInput, to: $0) })
            ) { GuitarInputChoices() }
            .pickerStyle(.segmented)
            .fixedSize()
            .help(Self.help)
            .disabled(!preferences.canChange)
        }
    }
}

extension GuitarInputPicker {
    /// What the choice is for, the pair's above all: a stereo pedal's two
    /// sides, never a guitar and a microphone, which it would mix.
    static let help = "Your guitar's input, or Stereo Pedal for a stereo pedal or modeler in both"
}

extension MacInput {
    /// The app's: the Mac's input, but under UI test the test's, never
    /// the Mac's, which would show the picker wherever an interface is
    /// plugged in and not on CI: the Mac's microphone, or the two inputs of
    /// an interface when the test asks for one.
    static func forApp() -> MacInput {
        #if DEBUG
            if UITestLibrary.isActive {
                return UITestLibrary.inputHasTwo ? .aTwoInputInterface : .theMacsMicrophone
            }
        #endif
        return MacInput()
    }

    /// A two-input interface, for a preview or a UI test.
    static var aTwoInputInterface: MacInput {
        MacInput(fixed: .init(name: "USB Audio Interface", inputCount: 2))
    }

    /// The Mac's own microphone, one input, for a preview or a UI test.
    static var theMacsMicrophone: MacInput {
        MacInput(fixed: .init(name: "MacBook Pro Microphone", inputCount: 1))
    }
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
            .environment(MacInput(fixed: .init(name: "Microphone", inputCount: 1)))
    }
    .environment(MacInput.aTwoInputInterface)
    .environment(PreferencesModel.preview(.empty()) { $0.guitarInput = .stereoPair })
}

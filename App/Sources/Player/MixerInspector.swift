import AudioEngine
import Library
import SwiftUI

/// One fader strip per stem, in the Inspector (HIG: "Inspectors").
struct MixerInspector: View {
    @Bindable var model: PlayerModel

    var body: some View {
        Form {
            ForEach(Stem.allCases, id: \.self) { stem in
                Section(stem.displayName) {
                    StemStrip(name: stem.displayName, settings: $model.mix[stem])
                }
            }
            Section("Tuning") {
                Toggle("Match standard tuning (A440)", isOn: $model.correctsTuning)
            }
        }
        .formStyle(.grouped)
        // Sized by its column, never by its rows, for the same reason as the
        // player beside it.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}

private struct StemStrip: View {
    let name: String
    @Binding var settings: StemSettings

    var body: some View {
        Slider(value: $settings.volume, in: 0...1) {
            Text("Volume")
        }
        .accessibilityLabel("\(name) volume")
        Toggle("Mute", isOn: $settings.isMuted)
            .accessibilityLabel("Mute \(name)")
        Toggle("Solo", isOn: $settings.isSoloed)
            .accessibilityLabel("Solo \(name)")
        Picker("Speaker", selection: $settings.placement) {
            Text("Left").tag(Placement.left)
            Text("Both").tag(Placement.center)
            Text("Right").tag(Placement.right)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("\(name) speaker")
    }
}

extension Stem {
    /// The name a guitarist recognizes; the guitar lives in "other".
    var displayName: String {
        switch self {
        case .drums: "Drums"
        case .bass: "Bass"
        case .other: "Guitar & Other"
        case .vocals: "Vocals"
        }
    }
}

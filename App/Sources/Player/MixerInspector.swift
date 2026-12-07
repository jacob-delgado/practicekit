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
            Section {
                Picker("Range", selection: $model.focus) {
                    Text("Whole Song").tag(FocusBand?.none)
                    ForEach(FocusBand.allCases, id: \.self) { band in
                        Text(band.title).tag(FocusBand?.some(band))
                    }
                }
                .accessibilityLabel("Hear only")
            } header: {
                Text("Hear Only")
            } footer: {
                Text(
                    model.focus.map(\.frequencies)
                        ?? "Filter the song to one register to pick out a part.")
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

extension FocusBand {
    /// How the band reads in the mixer and the Playback menu.
    var title: String {
        switch self {
        // Not "Bass": the band holds the kick and every part's low notes,
        // and the mixer's Bass is the bass part alone.
        case .lows: "Lows"
        case .lowMids: "Low Mids"
        case .highMids: "High Mids"
        case .highs: "Highs"
        }
    }

    /// The band's frequencies, as the mixer explains it: "40 Hz to 250 Hz".
    var frequencies: String {
        func hertz(_ value: Double) -> String {
            value >= 1_000 ? "\((value / 1_000).formatted()) kHz" : "\(Int(value)) Hz"
        }
        return "\(hertz(range.lowerBound)) to \(hertz(range.upperBound))"
    }
}

#Preview("Whole song") {
    MixerInspector(model: .preview())
        .frame(width: 300, height: 760)
}

#Preview("Hearing only the lows") {
    let model = PlayerModel.preview()
    model.focus = .lows
    // Scrolled to the end, near which Hear Only is, at the inspector's size.
    return MixerInspector(model: model)
        .defaultScrollAnchor(.bottom)
        .frame(width: 300, height: 760)
}

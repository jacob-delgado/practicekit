import AudioEngine
import Library
import SwiftUI

/// One fader strip per stem, in the Inspector (HIG: "Inspectors").
struct MixerInspector: View {
    @Bindable var model: PlayerModel

    var body: some View {
        Form {
            // First: playing the part yourself is what a guitarist opens
            // the mixer for, and finding Guitar & Other's Mute took a
            // knowledge of stems.
            Section {
                Toggle(
                    "No guitar",
                    isOn: Binding(
                        get: { model.guitarIsOff },
                        set: { $0 ? model.turnGuitarOff() : model.bringGuitarBack() })
                )
                // The switch's own name, as Mute's is: a form's switch
                // otherwise leaves its title in a text beside it.
                .accessibilityLabel("No guitar")
            } footer: {
                // Guitar & Other holds keys, horns and strings too; saying
                // so keeps a missing piano from reading as a fault.
                Text(
                    "Turns off Guitar & Other, so you can play the part yourself: the guitar, and keys or anything else that isn't drums, bass or vocals."
                )
                .foregroundStyle(.primary)
            }
            ForEach(Stem.allCases, id: \.self) { stem in
                Section(stem.displayName) {
                    StemStrip(name: stem.displayName, settings: $model.mix[stem])
                }
            }
            // Radio buttons, not segments: five choices in words don't fit
            // the inspector's width as segments, and a pop-up fails the
            // audit.
            Section {
                Picker("Hear only", selection: $model.focus) {
                    Text("Whole Song").tag(FocusBand?.none)
                    ForEach(FocusBand.allCases, id: \.self) { band in
                        Text("\(band.title): \(band.heard)").tag(FocusBand?.some(band))
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            } header: {
                Text("Hear Only")
            } footer: {
                Text(
                    "Filters what the faders let through. To pick out the guitar, solo Guitar & Other first."
                )
                .foregroundStyle(.primary)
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
        // "Solo" can read as a guitar solo; the help and VoiceOver say
        // what it does, and that two parts set to Solo both play.
        Toggle("Solo", isOn: $settings.isSoloed)
            .accessibilityLabel("Solo \(name)")
            .accessibilityHint("Plays only this part.")
            .help("Hear only \(name), and any other part set to Solo")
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

    /// What the band holds, in the words a guitarist uses. A guitar's
    /// notes sit low: open high E is 330 Hz, its 22nd fret under 1.2 kHz,
    /// so a solo is in Low Mids, and High Mids hold its bite and attack.
    var heard: String {
        switch self {
        case .lows: "bass, kick drum and low strings"
        case .lowMids: "most guitar notes, piano and voice"
        case .highMids: "pick attack and the bite of guitar and voice"
        case .highs: "cymbals, hi-hat and breath"
        }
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

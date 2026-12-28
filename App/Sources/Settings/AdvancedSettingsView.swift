import SwiftUI
import Tuner

/// Settings few people change, with the technical words they need: the
/// pitch of A above middle C, which the tuner, the app's own notes and
/// songs with Match Your Tuner on follow.
struct AdvancedSettingsView: View {
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var pitch = PitchOfA
        .standard.hertz

    var body: some View {
        Form {
            // "Tune to", not "Reference pitch": the words the tuner says
            // it ("Tuning to A = 442 Hz"), and a beginner's.
            Section("Pitch of A") {
                LabeledContent("Tune to") {
                    PlusMinus(
                        "Tune to", value: $pitch, in: AppSettings.tuningPitches,
                        names: .init(fewer: "Lower A", more: "Raise A"),
                        text: "A = \(PitchOfA(hertz: pitch).shownHertz) Hz", minWidth: 88)
                }
                // "Its own notes", not "plucked": the drone is held. The
                // pitch kept on one line, never "A =" at a line's end.
                let standard = "A\u{00A0}=\u{00A0}440\u{00A0}Hz"
                Text(
                    "The tuner, the app's own notes (Learn, the Quiz, the chord step, scales, the drone) and songs with Match Your Tuner on follow it. Exported mixes are tuned to \(standard). Most music today is tuned to \(standard)."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#Preview("A = 440 Hz") {
    UserDefaults.previews.set(PitchOfA.standard.hertz, forKey: AppSettings.tuningPitch)
    return AdvancedSettingsView().settingsPane()
}

#Preview("A = 442 Hz, dark") {
    UserDefaults.previews.set(442.0, forKey: AppSettings.tuningPitch)
    return AdvancedSettingsView().settingsPane()
        .preferredColorScheme(.dark)
}

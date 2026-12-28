import SwiftUI
import Tuner

/// Settings few people change, with the technical words they need: the
/// pitch of A above middle C, which the tuner and every note the app
/// plays follow.
struct AdvancedSettingsView: View {
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var pitch = PitchOfA
        .standard.hertz

    var body: some View {
        Form {
            Section("Tuning") {
                LabeledContent("Tuning pitch") {
                    PlusMinus(
                        "Tuning pitch", value: $pitch, in: AppSettings.tuningPitches,
                        names: .init(fewer: "Lower A", more: "Raise A"),
                        text: "A = \(PitchOfA(hertz: pitch).shownHertz) Hz", minWidth: 88)
                }
                Text(
                    "The pitch the tuner gives A above middle C (A4), which sets every string it tunes and every note the app plays. Exported mixes stay at 440 Hz, for other players. Most music uses 440 Hz: change it only to match an instrument tuned a little higher or lower, such as a piano."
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

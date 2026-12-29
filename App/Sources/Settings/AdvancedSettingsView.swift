import Journal
import SwiftUI
import Tuner

/// Settings few people change, with the technical words they need: the
/// pitch of A above middle C, which the tuner, the app's own notes and
/// songs with Match Your Tuner on follow.
struct AdvancedSettingsView: View {
    /// Who's practicing, whose pitch of A this is.
    let people: PeopleModel
    /// Their preferences, the pitch of A among them.
    let preferences: PreferencesModel

    var body: some View {
        Form {
            // "Tune to", not "Reference pitch": the words the tuner says
            // it ("Tuning to A = 442 Hz"), and a beginner's.
            Section {
                LabeledContent("Tune to") {
                    PlusMinus(
                        "Tune to",
                        value: Binding(
                            get: { preferences.pitchOfA.hertz },
                            set: { preferences.set(\.pitchOfAHertz, to: $0) }),
                        in: PitchOfA.offered, names: .init(fewer: "Lower A", more: "Raise A"),
                        text: "A = \(preferences.pitchOfA.shownHertz) Hz", minWidth: 88
                    )
                    .disabled(!preferences.canChange)
                }
                // "Its own notes", not "plucked": the drone is held. The
                // pitch kept on one line, never "A =" at a line's end.
                let standard = "A\u{00A0}=\u{00A0}440\u{00A0}Hz"
                Text(
                    "The tuner, the app's own notes (Learn, the Quiz, the chord step, scales, the drone) and songs with Match Your Tuner on follow it. Exported mixes are tuned to \(standard). Most music today is tuned to \(standard)."
                )
                .fixedSize(horizontal: false, vertical: true)
            } header: {
                // Named when there is someone else, whose pitch this isn't.
                Text(people.whoseSettings.map { "Pitch of A, for \($0)" } ?? "Pitch of A")
                    .accessibilityAddTraits(.isHeader)
            } footer: {
                EveryoneHasTheirOwnSettings(people: people)
            }
        }
    }
}

/// Advanced for Sam, alone or with `others` too, or for the one of them
/// named `practicing`, Sam's pitch of A as `change` leaves the standard.
@MainActor
private func advancedPreview(
    with others: [String] = [], practicing: String? = nil,
    _ change: @escaping (inout Person.Preferences) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    return AdvancedSettingsView(
        people: .preview(library, adding: others, practicing: practicing),
        preferences: .preview(library, changing: change)
    )
    .settingsPane()
}

#Preview("A = 440 Hz") {
    advancedPreview()
}

#Preview("A = 442 Hz, Ana practicing too, dark") {
    advancedPreview(with: ["Ana"]) { $0.pitchOfAHertz = 442 }
        .preferredColorScheme(.dark)
}

#Preview("A long name, practicing beside Sam") {
    advancedPreview(
        with: ["Maria Fernanda Castellanos-Whitfield"],
        practicing: "Maria Fernanda Castellanos-Whitfield")
}

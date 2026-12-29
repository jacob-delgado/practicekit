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
                if let current = people.current, people.people.count > 1 {
                    Text("Pitch of A, for \(current.name)")
                } else {
                    Text("Pitch of A")
                }
            }
        }
    }
}

/// Advanced for Sam, alone or with Ana too, their pitch of A as `change`
/// leaves the standard.
@MainActor
private func advancedPreview(
    with others: [String] = [], _ change: @escaping (inout Person.Preferences) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    library.problems.attempt(.notSaved("the preview's people")) {
        for name in others { _ = try library.journal.addPerson(named: name, role: .student) }
    }
    return AdvancedSettingsView(
        people: PeopleModel(
            journal: library.journal, removedTakes: PreviewLibrary.removedTakes,
            problems: library.problems, defaults: .previews),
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

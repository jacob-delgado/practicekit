import Journal
import SwiftUI
import Tuner

/// What the first window opens on (docs/design.md, *Opening the app*): the
/// tuner filling the window, then on to Play. Return says the guitar is in
/// tune and starts the rig; Escape skips to Play with the rig off. "I'll
/// Use My Own Tuner" stops opening on the tuner, says where to turn it back
/// on, then goes to Play with the rig off.
struct LaunchTunerView: View {
    @Bindable var model: TunerModel
    /// Showing, or saying where to turn it back on; each button moves it
    /// on, and the window does what leaving it asks.
    @Binding var screen: LaunchTunerScreen
    /// Whose "Open on the tuner" "I'll Use My Own Tuner" turns off.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?
    /// Who's practicing, named where someone else practices here too.
    @Environment(PeopleModel.self) private var people: PeopleModel?

    /// What "I'll Use My Own Tuner" says before going on to Play, naming
    /// `whose` setting it turned off, where someone else practices too.
    static func whereToTurnItBackOn(for whose: String?) -> (title: String, message: String) {
        (
            title: whose.map { "PracticeKit Will Open on Play for \($0)" }
                ?? "PracticeKit Will Open on Play",
            message:
                "To open on the tuner again, turn on “Open on the tuner” in Settings › General."
        )
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("Tune Up").pageTitleStyle()
            TunerView(model: model) {
                do throws(LaunchTunerScreen.Refusal) {
                    try screen.usingOwnTuner()
                    preferences?.set(\.opensOnTuner, to: false)
                } catch {
                    Self.staysAsItIs(refusing: error)
                }
            }
            HStack {
                Button("Skip") {
                    do throws(LaunchTunerScreen.Refusal) {
                        try screen.skipped()
                    } catch {
                        Self.staysAsItIs(refusing: error)
                    }
                }
                .keyboardShortcut(.cancelAction)
                Button("I'm in Tune, Start Playing") {
                    do throws(LaunchTunerScreen.Refusal) {
                        try screen.inTune()
                    } catch {
                        Self.staysAsItIs(refusing: error)
                    }
                }
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // However it is closed, on to Play: the tuner is the person's own.
        .alert(
            Self.whereToTurnItBackOn(for: people?.whoseSettings).title,
            isPresented: Binding(
                get: { screen == .sayingWhereToTurnItBackOn },
                set: { showing in
                    guard !showing else { return }
                    do throws(LaunchTunerScreen.Refusal) {
                        try screen.toldWhereToTurnItBackOn()
                    } catch {
                        Self.staysAsItIs(refusing: error)
                    }
                })
        ) {
            Button("OK") {}
        } message: {
            Text(Self.whereToTurnItBackOn(for: people?.whoseSettings).message)
        }
    }
}

extension LaunchTunerView {
    /// A button that isn't on the tuner as it shows (a second press as it
    /// goes) changes nothing, and has nothing to tell the person.
    fileprivate static func staysAsItIs(refusing refusal: LaunchTunerScreen.Refusal) {
        switch refusal {
        case .notShowing, .notSayingWhereToTurnItBackOn: break
        }
    }
}

#Preview("Tuning up, A string sharp") {
    LaunchTunerView(model: .preview(.aString(cents: 8)), screen: .constant(.showing))
        .frame(width: 960, height: 760)
}

// The alert's words in a plain view: an alert presented in a preview
// crashes the preview's host. Its UI test sees the alert itself.
#Preview("Using my own tuner: where to turn it back on") {
    let words = LaunchTunerView.whereToTurnItBackOn(for: nil)
    return VStack(spacing: 8) {
        Text(words.title).font(.headline)
        Text(words.message)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Using my own tuner, Sam's, Ana practicing here too") {
    let words = LaunchTunerView.whereToTurnItBackOn(for: "Sam")
    return VStack(spacing: 8) {
        Text(words.title).font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        Text(words.message)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Tuning up, Sam's, Ana practicing here too") {
    LaunchTunerView(model: .preview(.aString(cents: 8)), screen: .constant(.showing))
        .frame(width: 960, height: 760)
        .environment(PeopleModel.preview(.practiced(), adding: ["Ana"]))
}

#Preview("Microphone not allowed") {
    LaunchTunerView(model: .preview(.silence, allowed: false), screen: .constant(.showing))
        .frame(width: 960, height: 760)
}

#Preview("Tuning up, dark") {
    LaunchTunerView(model: .preview(.aString(cents: 8)), screen: .constant(.showing))
        .frame(width: 960, height: 760)
        .preferredColorScheme(.dark)
}

import SwiftUI

/// What the first window opens on (docs/design.md, *Opening the app*): the
/// tuner filling the window, then on to Play. Return says the guitar is in
/// tune and starts the rig; Escape skips to Play with the rig off. "I'll
/// Use My Own Tuner" stops opening on the tuner, says where to turn it back
/// on, then goes to Play with the rig off.
struct LaunchTunerView: View {
    @Bindable var model: TunerModel
    /// Leaves the tuner; true to start playing through the rig.
    let done: (_ startPlaying: Bool) -> Void
    @AppStorage(AppSettings.opensOnTuner, store: AppSettings.store) private var opensOnTuner = true
    @State private var isSayingWhereToTurnItBackOn = false

    /// What "I'll Use My Own Tuner" says before going on to Play.
    static let whereToTurnItBackOn = (
        title: "PracticeKit Will Open on Play",
        message: "To open on the tuner again, turn on “Open on the tuner” in Settings › General."
    )

    var body: some View {
        VStack(spacing: 24) {
            Text("Tune Up").font(.pageTitle)
            TunerView(model: model) {
                opensOnTuner = false
                isSayingWhereToTurnItBackOn = true
            }
            HStack {
                Button("Skip") { done(false) }
                    .keyboardShortcut(.cancelAction)
                Button("I'm in Tune, Start Playing") { done(true) }
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { model.stop() }
        // However it is closed, on to Play: the tuner is the person's own.
        .alert(
            Self.whereToTurnItBackOn.title,
            isPresented: Binding(
                get: { isSayingWhereToTurnItBackOn },
                set: { showing in
                    isSayingWhereToTurnItBackOn = showing
                    if !showing { done(false) }
                })
        ) {
            Button("OK") {}
        } message: {
            Text(Self.whereToTurnItBackOn.message)
        }
    }
}

#Preview("Tuning up, A string sharp") {
    LaunchTunerView(model: .preview(.aString(cents: 8))) { _ in }
        .frame(width: 960, height: 760)
}

// The alert's words in a plain view: an alert presented in a preview
// crashes the preview's host. Its UI test sees the alert itself.
#Preview("Using my own tuner: where to turn it back on") {
    VStack(spacing: 8) {
        Text(LaunchTunerView.whereToTurnItBackOn.title).font(.headline)
        Text(LaunchTunerView.whereToTurnItBackOn.message)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
    .frame(width: 260)
    .padding(20)
}

#Preview("Microphone not allowed") {
    LaunchTunerView(model: .preview(.silence, allowed: false)) { _ in }
        .frame(width: 960, height: 760)
}

#Preview("Tuning up, dark") {
    LaunchTunerView(model: .preview(.aString(cents: 8))) { _ in }
        .frame(width: 960, height: 760)
        .preferredColorScheme(.dark)
}

import SwiftUI

/// What the first window opens on (docs/design.md, *Opening the app*): the
/// tuner filling the window, then on to Play. Return says the guitar is in
/// tune and starts the rig; Escape skips to Play with the rig off.
struct LaunchTunerView: View {
    @Bindable var model: TunerModel
    /// Leaves the tuner; true to start playing through the rig.
    let done: (_ startPlaying: Bool) -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("Tune Up").font(.pageTitle)
            TunerView(model: model) { done(false) }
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
    }
}

#Preview("Tuning up, A string sharp") {
    LaunchTunerView(model: .preview(.aString(cents: 8))) { _ in }
        .frame(width: 960, height: 760)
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

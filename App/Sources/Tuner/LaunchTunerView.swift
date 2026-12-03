import SwiftUI

/// What the first window opens on (docs/design.md, *Opening the app*): the
/// tuner filling the window, then on to practice. Return says the guitar is
/// in tune; Escape skips.
struct LaunchTunerView: View {
    @Bindable var model: TunerModel
    let done: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Text("Tune Up").font(.largeTitle.bold())
            TunerView(model: model, ownTuner: done)
            HStack {
                Button("Skip", action: done)
                    .keyboardShortcut(.cancelAction)
                Button("I'm in Tune", action: done)
                    .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onDisappear { model.stop() }
    }
}

import AudioEngine
import SwiftUI

/// Why the click can't play, at the Metronome window's top in Start the
/// Click's place, with what to do: Open Sound Settings, and Try Again,
/// the window's default button, on Return, which Space presses too,
/// through the Playback menu (a button takes one key). VoiceOver's focus
/// goes to the reason as the window opens on it, and again each time ⌘K
/// or the bar's No Click Sound asks why (``MetronomeModel/whyAsked``).
struct MetronomeProblem: View {
    let model: MetronomeModel
    /// Why, as the model says it.
    let reason: String
    @AccessibilityFocusState private var reasonFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TintedIconLabel.problem(reason)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($reasonFocused)
            HStack(spacing: 12) {
                Spacer()
                SoundSettingsButton()
                Button("Try Again", action: model.tryAgainAsked)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .onAppear { reasonFocused = true }
        .onChange(of: model.whyAsked) { reasonFocused = true }
    }
}

#Preview("Couldn't reach the speakers") {
    let model = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
    return Form {
        MetronomeProblem(model: model, reason: model.problem ?? "")
    }
    .formStyle(.grouped)
    .frame(width: 560)
}

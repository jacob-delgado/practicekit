import AudioEngine
import SwiftUI

/// Why the click can't play, at the Metronome window's top in Start the
/// Click's place, with what to do: Open Sound Settings, and Try Again,
/// the window's default button, on Return, which Space presses too,
/// through the Playback menu (a button takes one key). A Try Again that
/// works starts the click, as ⌘K and the bar's No Click Sound do: the
/// click is the answer.
///
/// VoiceOver hears the reason as the window opens on it, and each time a
/// Try Again, here or by ⌘K or the bar, still can't reach the speakers
/// (``MetronomeModel/whyAsked``): its focus is brought to the reason, or,
/// on it already, where moving it would say nothing, the reason is said.
struct MetronomeProblem: View {
    let click: Click
    /// Why, as the model says it.
    let reason: String
    /// VoiceOver's focus in the window, which comes here.
    var focus: AccessibilityFocusState<MetronomeFocus?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TintedIconLabel.problem(reason)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused(focus, equals: .reason)
            HStack(spacing: 12) {
                Spacer()
                SoundSettingsButton()
                Button("Try Again") { click.startTryingAgain() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityFocused(focus, equals: .tryAgain)
            }
        }
        .onAppear { focus.wrappedValue = .reason }
        .onChange(of: click.metronome.whyAsked) {
            if focus.wrappedValue == .reason {
                AccessibilityNotification.Announcement(reason).post()
            } else {
                focus.wrappedValue = .reason
            }
        }
    }
}

/// Where VoiceOver's focus is held in the Metronome window: on why the
/// click can't play, or Try Again, and on Start or Stop, which takes
/// their place once the click plays.
enum MetronomeFocus: Hashable {
    case reason, tryAgain, startOrStop
}

#Preview("Couldn't reach the speakers") {
    @Previewable @AccessibilityFocusState var focus: MetronomeFocus?
    let model = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
    Form {
        MetronomeProblem(click: Click(metronome: model), reason: model.problem ?? "", focus: $focus)
    }
    .formStyle(.grouped)
    .frame(width: 560)
}

#Preview("Tried again, still couldn't reach the speakers") {
    @Previewable @AccessibilityFocusState var focus: MetronomeFocus?
    let model = {
        let model = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
        model.askWhy()
        return model
    }()
    Form {
        MetronomeProblem(click: Click(metronome: model), reason: model.problem ?? "", focus: $focus)
    }
    .formStyle(.grouped)
    .frame(width: 560)
}

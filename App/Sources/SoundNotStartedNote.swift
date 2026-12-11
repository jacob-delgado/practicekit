import Accessibility
import SwiftUI

/// Says the Mac's sound output wouldn't start a sound, and what to do,
/// beside the button that opens Sound settings. VoiceOver hears it as it
/// appears: the press that failed moved no focus to it.
struct SoundNotStartedNote: View {
    /// The button to press again once the output is chosen: "Listen", or
    /// "Play".
    let pressAgain: String

    private var sentence: String {
        "Your Mac couldn't play sound. In Sound settings, choose your speakers or headphones, "
            + "then press \(pressAgain) again."
    }

    var body: some View {
        HStack {
            TintedIconLabel.problem(sentence)
            SoundSettingsButton()
        }
        .onAppear { AccessibilityNotification.Announcement(sentence).post() }
    }
}

#Preview("A stem that wouldn't play") {
    SoundNotStartedNote(pressAgain: "Listen")
        .frame(width: 560)
        .padding()
}

#Preview("A take that wouldn't play") {
    SoundNotStartedNote(pressAgain: "Play")
        .frame(width: 560)
        .padding()
}

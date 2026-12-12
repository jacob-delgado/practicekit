import Accessibility
import SwiftUI

/// Says the Mac's sound output wouldn't start a sound, and what to do,
/// beside the button that opens Sound settings.
struct SoundNotStartedNote: View {
    /// The button to press again once the output is chosen: "Listen", or
    /// "Play".
    let pressAgain: String

    var body: some View {
        HStack {
            TintedIconLabel.problem(Self.sentence(pressAgain: pressAgain))
            SoundSettingsButton()
        }
    }

    /// Tells VoiceOver the note's sentence, as a press fails: the press
    /// moved no focus to the note, and a failure again leaves it on screen
    /// as it was, so its appearing can't be what speaks.
    static func announce(pressAgain: String) {
        AccessibilityNotification.Announcement(sentence(pressAgain: pressAgain)).post()
    }

    private static func sentence(pressAgain: String) -> String {
        "Your Mac couldn't play sound. In Sound settings, choose your speakers or headphones, "
            + "then press \(pressAgain) again."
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

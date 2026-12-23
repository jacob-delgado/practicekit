import SwiftUI

/// Why the looper is paused, what it kept, and the way on: beside a pause
/// with the amp off, the button that turns it on, as Play's top button
/// does; for a rig that can't play, a pointer to Play's note at its top,
/// which says what puts it right, as a button here would only fail again.
/// As that button fails, it goes, and VoiceOver's focus moves to the
/// sentence, which reads the new reason, rather than to nowhere.
struct LooperPauseNote: View {
    let reason: LooperModel.PauseReason
    let droppedLayer: Bool
    let layers: Int
    /// What Play's top button switches, in its words: "Amp", or "Sound".
    let switchName: String
    /// Play's top button's title while the rig is off.
    let turnOnTitle: String
    let turnOn: () -> Void
    /// How many times `turnOn` failed so far.
    var turnOnsRefused = 0

    @AccessibilityFocusState private var sentenceFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(
                reason.sentence(droppedLayer: droppedLayer, layers: layers, switchName: switchName)
            )
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityFocused($sentenceFocused)
            if reason == .turnedOff {
                Button(turnOnTitle, action: turnOn)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Looper paused")
        .onChange(of: turnOnsRefused) { sentenceFocused = true }
    }
}

extension LooperModel.PauseReason {
    /// What stopped the looper, to follow "Looper paused: ": "the amp is
    /// off".
    func cause(switchName: String) -> String {
        switch self {
        case .turnedOff: "the \(switchName.lowercased()) is off"
        case .cantPlay(.inputStopped): "your guitar's sound stopped"
        case .cantPlay(.noInput): "no sound input is connected"
        case .cantPlay(.microphoneNotAllowed): "PracticeKit isn't allowed to use the microphone"
        }
    }

    /// What the paused looper shows: why, what it kept, and how to go on.
    /// "Paused while the amp is off. Your 2 layers are kept. Turn the amp
    /// on to keep looping."
    func sentence(droppedLayer: Bool, layers: Int, switchName: String) -> String {
        let why = cause(switchName: switchName)
        let kept: String? =
            switch layers {
            case 0: nil
            case 1: "Your 1 layer is kept."
            default: "Your \(layers) layers are kept."
            }
        return switch self {
        case .turnedOff:
            Self.joined(
                "Paused while \(why).", droppedLayer ? Self.leftOut : nil, kept,
                "Turn the \(switchName.lowercased()) on to \(layers > 0 ? "keep looping" : "record")."
            )
        case .cantPlay:
            Self.joined(
                "Paused: \(why).", droppedLayer ? Self.leftOut : nil, kept,
                "The note at the top of Play says what to do.")
        }
    }

    /// What VoiceOver hears as the looper pauses: "Looper paused: the amp
    /// is off. Your layers are kept."
    func announcement(droppedLayer: Bool, layers: Int, switchName: String) -> String {
        let kept: String? =
            switch layers {
            case 0: nil
            case 1: "Your layer is kept."
            default: "Your layers are kept."
            }
        return Self.joined(
            "Looper paused: \(cause(switchName: switchName)).", droppedLayer ? Self.leftOut : nil,
            kept)
    }

    private static let leftOut = "The layer being recorded wasn't kept."

    /// The sentences there are, one after another.
    private static func joined(_ sentences: String?...) -> String {
        sentences.compactMap(\.self).joined(separator: " ")
    }
}

#Preview("Paused with the amp off, 2 layers kept") {
    LooperPauseNote(
        reason: .turnedOff, droppedLayer: false, layers: 2, switchName: "Amp",
        turnOnTitle: "Turn Amp On", turnOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused with the sound off, the layer being recorded left out") {
    LooperPauseNote(
        reason: .turnedOff, droppedLayer: true, layers: 1, switchName: "Sound",
        turnOnTitle: "Turn Sound On", turnOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused, the guitar's sound stopped") {
    LooperPauseNote(
        reason: .cantPlay(.inputStopped), droppedLayer: false, layers: 3, switchName: "Amp",
        turnOnTitle: "Turn Amp On", turnOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused, the microphone not allowed") {
    LooperPauseNote(
        reason: .cantPlay(.microphoneNotAllowed), droppedLayer: false, layers: 0,
        switchName: "Amp", turnOnTitle: "Turn Amp On", turnOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

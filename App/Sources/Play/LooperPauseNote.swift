import SwiftUI

/// Why the looper is paused, what it kept, and the way on: beside a pause
/// with the amp off, or the sound devices changed, the button that turns
/// it on, as Play's top button does; for a rig that can't play, a pointer
/// to Play's note at its top, which says what puts it right, as a button
/// here would only fail again.
/// As that button fails, it goes, and VoiceOver's focus moves to the
/// sentence, which reads the new reason, rather than to nowhere.
struct LooperPauseNote: View {
    let reason: LooperModel.PauseReason
    let droppedLayer: Bool
    let layers: Int
    /// Play's top button while the rig is off, as it reads now, and what
    /// it switches on.
    let turnOn: InputProblem.TurnOn
    let turnRigOn: () -> Void
    /// How many times `turnRigOn` failed so far.
    var turnOnsRefused = 0

    @AccessibilityFocusState private var sentenceFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(reason.sentence(droppedLayer: droppedLayer, layers: layers, turnOn: turnOn))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($sentenceFocused)
            if reason.offersTurnOn {
                Button(turnOn.title, action: turnRigOn)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Looper paused")
        .onChange(of: turnOnsRefused) { sentenceFocused = true }
    }
}

extension LooperModel.PauseReason {
    /// Whether turning the rig on goes on from it: the amp turned off, or
    /// the sound devices changed, where it plays on the new ones; for any
    /// other reason it would only fail again.
    var offersTurnOn: Bool {
        switch self {
        case .turnedOff, .cantPlay(.devicesChanged): true
        case .cantPlay: false
        }
    }

    /// What stopped the looper, to follow "Looper paused: ": "the amp is
    /// off".
    func cause(switchName: String) -> String {
        switch self {
        case .turnedOff: "the \(switchName.lowercased()) is off"
        case .cantPlay(.inputStopped): "your guitar's sound stopped"
        case .cantPlay(.devicesChanged): "your Mac's sound devices changed"
        case .cantPlay(.noInput): "no sound input is connected"
        case .cantPlay(.microphoneNotAllowed): "PracticeKit isn't allowed to use the microphone"
        }
    }

    /// What the paused looper shows: why, what it kept, and how to go on.
    /// "Paused while the amp is off. Your 2 layers are kept. Turn the amp
    /// on to keep looping."
    func sentence(droppedLayer: Bool, layers: Int, turnOn: InputProblem.TurnOn) -> String {
        let why = cause(switchName: turnOn.switchName)
        let kept: String? =
            switch layers {
            case 0: nil
            case 1: "Your 1 layer is kept."
            default: "Your \(layers) layers are kept."
            }
        let paused = self == .turnedOff ? "Paused while \(why)." : "Paused: \(why)."
        return Self.joined(
            paused, droppedLayer ? Self.leftOut : nil, kept, goOn(layers: layers, turnOn: turnOn))
    }

    /// How to go on from the pause: "Turn the amp on to keep looping.",
    /// or after the devices changed, Play's note's own words.
    private func goOn(layers: Int, turnOn: InputProblem.TurnOn) -> String {
        let toDo = layers > 0 ? "keep looping" : "record"
        switch self {
        case .turnedOff:
            return "Turn the \(turnOn.switchName.lowercased()) on to \(toDo)."
        case .cantPlay(.devicesChanged):
            return turnOn.needsHeadphones
                ? "Put on headphones, then choose \(turnOn.title)."
                : "Choose \(turnOn.title) to \(toDo)."
        case .cantPlay:
            return "The note at the top of Play says what to do."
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
        reason: .turnedOff, droppedLayer: false, layers: 2, turnOn: .init(title: "Turn Amp On"),
        turnRigOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused with the sound off, the layer being recorded left out") {
    LooperPauseNote(
        reason: .turnedOff, droppedLayer: true, layers: 1,
        turnOn: .init(title: "Turn Sound On", switchName: "Sound"), turnRigOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused, the guitar's sound stopped") {
    LooperPauseNote(
        reason: .cantPlay(.inputStopped), droppedLayer: false, layers: 3,
        turnOn: .init(title: "Turn Amp On"), turnRigOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused, the sound devices changed to the Mac's own") {
    LooperPauseNote(
        reason: .cantPlay(.devicesChanged), droppedLayer: false, layers: 2,
        turnOn: .init(title: "Turn Amp On", needsHeadphones: true), turnRigOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

#Preview("Paused, the microphone not allowed") {
    LooperPauseNote(
        reason: .cantPlay(.microphoneNotAllowed), droppedLayer: false, layers: 0,
        turnOn: .init(title: "Turn Amp On"), turnRigOn: {}
    )
    .frame(width: 560, alignment: .leading)
    .padding()
}

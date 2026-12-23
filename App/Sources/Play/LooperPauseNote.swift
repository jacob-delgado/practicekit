import SwiftUI

/// Why the looper is paused, what it kept, and the way on, with its own
/// buttons, as Play's note at the page's top is out of sight from here:
/// the one that opens the settings that put a problem right, where it
/// has one, and the one that turns the rig on, as Play's top button does.
/// As the rig fails to start, from here, Play's button or Space,
/// VoiceOver's focus moves to the sentence, which reads the new reason,
/// rather than staying on a press that did nothing; the keyboard's stays
/// on Turn Amp On, which every pause shows.
struct LooperPauseNote: View {
    let reason: LooperModel.PauseReason
    let droppedLayer: Bool
    let layers: Int
    /// Play's top button while the rig is off, as it reads now, and what
    /// it switches on.
    let turnOn: InputProblem.TurnOn
    let turnRigOn: () -> Void
    /// How many times the rig failed to start so far.
    var startsRefused = 0

    @AccessibilityFocusState private var sentenceFocused: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(reason.sentence(droppedLayer: droppedLayer, layers: layers, turnOn: turnOn))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($sentenceFocused)
            HStack(spacing: 12) {
                if let settings = reason.settings {
                    Button(settings.title) { openURL(settings.url) }
                }
                Button(turnOn.title, action: turnRigOn)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Looper paused")
        .onChange(of: startsRefused) { sentenceFocused = true }
    }
}

extension LooperModel.PauseReason {
    /// The System Settings pane that puts the reason right, and the
    /// button that opens it; nil when turning the rig on is all it takes.
    var settings: (title: String, url: URL)? {
        switch self {
        case .turnedOff: nil
        case .cantPlay(let problem): problem.settings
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
        let paused = self == .turnedOff ? "Paused while \(why)." : "Paused: \(why)."
        return Self.joined(
            paused, droppedLayer ? Self.leftOut : nil,
            Self.kept(layers, droppedLayer: droppedLayer),
            goOn(layers: layers, turnOn: turnOn))
    }

    /// "Your 2 layers are kept.", or, after the one being recorded was
    /// left out, "Your other 2 layers are kept."; nil with none.
    private static func kept(_ layers: Int, droppedLayer: Bool) -> String? {
        switch (layers, droppedLayer) {
        case (0, _): nil
        case (1, false): "Your 1 layer is kept."
        case (1, true): "Your other layer is kept."
        case (_, false): "Your \(layers) layers are kept."
        case (_, true): "Your other \(layers) layers are kept."
        }
    }

    /// How to go on from the pause, in the words of Play's note for the
    /// same problem: "Turn the amp on to keep looping.", "Check that your
    /// guitar or microphone is still connected, then choose Turn Amp On."
    private func goOn(layers: Int, turnOn: InputProblem.TurnOn) -> String {
        let toDo = layers > 0 ? "keep looping" : "record"
        let then = "then choose \(turnOn.title)."
        return switch self {
        case .turnedOff:
            "Turn the \(turnOn.switchName.lowercased()) on to \(toDo)."
        case .cantPlay(.devicesChanged):
            turnOn.needsHeadphones
                ? "Put on headphones, \(then)" : "Choose \(turnOn.title) to \(toDo)."
        case .cantPlay(.inputStopped):
            "Check that your guitar or microphone is still connected, \(then)"
        case .cantPlay(.noInput):
            "Connect your guitar or a microphone to your Mac, choose it in Sound settings, \(then)"
        case .cantPlay(.microphoneNotAllowed):
            "Allow PracticeKit in Privacy & Security settings, \(then)"
        }
    }

    /// What VoiceOver hears as the looper pauses: "Looper paused: the amp
    /// is off. Your layers are kept." Play says why the rig stopped by
    /// itself, in its note's words, so that pause leaves the why out:
    /// "Looper paused. Your layers are kept."
    func announcement(droppedLayer: Bool, layers: Int, switchName: String) -> String {
        let other = droppedLayer ? "other " : ""
        let kept: String? =
            switch layers {
            case 0: nil
            case 1: "Your \(other)layer is kept."
            default: "Your \(other)layers are kept."
            }
        let why = self == .turnedOff ? ": \(cause(switchName: switchName))" : ""
        let paused = "Looper paused\(why)."
        return Self.joined(paused, droppedLayer ? Self.leftOut : nil, kept)
    }

    private static let leftOut = "The layer you were recording was left out."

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

#Preview("Paused, no sound input") {
    LooperPauseNote(
        reason: .cantPlay(.noInput), droppedLayer: true, layers: 4,
        turnOn: .init(title: "Turn Amp On"), turnRigOn: {}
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

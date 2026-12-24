import AVFoundation
import SwiftUI

/// Why PracticeKit can't hear the guitar, and what puts it right: the
/// tuner, Play and recording a take each meet these.
enum InputProblem: Equatable {
    /// The person hasn't let PracticeKit use the microphone.
    case microphoneNotAllowed
    /// No sound input is connected, or none is chosen; also one chosen
    /// whose sound won't start, which recording a take can't tell apart.
    case noInput
    /// The input stopped while playing: a guitar's interface or a USB
    /// microphone unplugged, most likely.
    case inputStopped
    /// The Mac's sound devices changed while playing, input or output
    /// (headphones or an audio interface plugged in or out, AirPods
    /// connecting), which stopped it: it plays again on the devices there
    /// are now.
    case devicesChanged

    /// The screen's way to start the input again after it stopped: its
    /// button, as it reads now ("Turn Amp On", "Start Looper"), what it
    /// switches on ("Amp", or "Sound" with the pedal's own sound), and
    /// whether the input is now the Mac's own microphone, which would hear
    /// its speakers.
    struct TurnOn: Equatable {
        var title: String
        var switchName = "Amp"
        var needsHeadphones = false
    }

    /// What happened and what to do, in a sentence or two, naming the
    /// screen's button that starts the input again, if it has one.
    func sentence(turnOn: TurnOn? = nil) -> String {
        switch self {
        case .microphoneNotAllowed:
            "PracticeKit can't hear your guitar: it isn't allowed to use the microphone."
        case .noInput:
            "No sound input is connected. Connect your guitar or a microphone to your Mac, "
                + (turnOn.map { "choose it in Sound settings, then choose \($0.title)." }
                    ?? "then choose it in Sound settings.")
        case .inputStopped:
            "Your guitar's sound stopped. Check that your guitar or microphone is still connected"
                + (turnOn.map { ", then choose \($0.title)." } ?? ".")
        case .devicesChanged:
            Self.devicesChanged(turnOn: turnOn)
        }
    }

    /// "Your Mac's sound devices changed, so the amp stopped. Choose Turn
    /// Amp On to play again.", or, with the Mac's own microphone now the
    /// input, "…Put on headphones, then choose Turn Amp On."
    private static func devicesChanged(turnOn: TurnOn?) -> String {
        guard let turnOn else { return "Your Mac's sound devices changed, so playing stopped." }
        let stopped =
            "Your Mac's sound devices changed, so the \(turnOn.switchName.lowercased()) stopped."
        return turnOn.needsHeadphones
            ? "\(stopped) Put on headphones, then choose \(turnOn.title)."
            : "\(stopped) Choose \(turnOn.title) to play again."
    }

    /// The System Settings pane that puts it right, and the button that
    /// opens it; nil when the fix is on the screen already.
    var settings: (title: String, url: URL)? {
        switch self {
        case .microphoneNotAllowed:
            URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            )
            .map { ("Open Privacy Settings", $0) }
        case .noInput:
            URL(string: "x-apple.systempreferences:com.apple.preference.sound?input")
                .map { ("Open Sound Settings", $0) }
        case .inputStopped, .devicesChanged:
            nil
        }
    }

    /// `.microphoneNotAllowed` when the person, or a profile, has refused
    /// PracticeKit the microphone: an input then starts but hears only
    /// silence, so starting one checks first. Nil when it's allowed or not
    /// asked yet, as starting the input asks.
    static var refusedMicrophone: InputProblem? {
        #if DEBUG
            if UITestLibrary.isActive {
                return UITestLibrary.microphoneRefused ? .microphoneNotAllowed : nil
            }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .denied, .restricted: return .microphoneNotAllowed
        default: return nil
        }
    }

    /// Whether PracticeKit may use the microphone, asking the person the
    /// first time: what may listen checks before it starts.
    static func microphoneAllowed() async -> Bool {
        guard refusedMicrophone == nil else { return false }
        #if DEBUG
            if UITestLibrary.isActive { return true }
        #endif
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .audio)
        default: return false
        }
    }
}

/// An input problem's sentence, and the button that opens the settings
/// that put it right.
struct InputProblemView: View {
    let problem: InputProblem
    var alignment = HorizontalAlignment.leading
    /// The screen's button that starts the input again, if it has one.
    var turnOn: InputProblem.TurnOn?
    /// How many times the screen asked for VoiceOver's focus on the
    /// sentence: each one moves it there.
    var focusesAsked = 0
    @AccessibilityFocusState private var sentenceFocused: Bool
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: alignment, spacing: 8) {
            Text(problem.sentence(turnOn: turnOn))
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($sentenceFocused)
            if let settings = problem.settings {
                Button(settings.title) { openURL(settings.url) }
            }
        }
        // As wide as it's given, its lines at its own edge: a frame wider
        // than the sentence centered it, an indent nothing explained.
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
        .onChange(of: focusesAsked) { sentenceFocused = true }
    }
}

#Preview("No input") {
    InputProblemView(problem: .noInput)
        .frame(width: 480)
        .padding()
}

#Preview("The sound stopped, on Play with My Pedal's sound") {
    InputProblemView(
        problem: .inputStopped, turnOn: .init(title: "Turn Sound On", switchName: "Sound")
    )
    .frame(width: 480)
    .padding()
}

#Preview("The sound devices changed, on Play") {
    InputProblemView(problem: .devicesChanged, turnOn: .init(title: "Turn Amp On"))
        .frame(width: 480)
        .padding()
}

#Preview("The sound devices changed to the Mac's own, on Play") {
    InputProblemView(
        problem: .devicesChanged, turnOn: .init(title: "Turn Amp On", needsHeadphones: true)
    )
    .frame(width: 480)
    .padding()
}

#Preview("Microphone not allowed, centered") {
    InputProblemView(problem: .microphoneNotAllowed, alignment: .center)
        .frame(width: 480)
        .padding()
}

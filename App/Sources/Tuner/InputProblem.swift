import AVFoundation
import SwiftUI

/// Why PracticeKit can't hear the guitar, and what puts it right: the
/// tuner, Play and recording a take each meet these.
enum InputProblem: Equatable {
    /// The person hasn't let PracticeKit use the microphone.
    case microphoneNotAllowed
    /// No sound input is connected, or none is chosen.
    case noInput
    /// The input stopped while playing: unplugged, most likely.
    case inputStopped

    /// What happened and what to do, in a sentence or two.
    var sentence: String {
        switch self {
        case .microphoneNotAllowed:
            "PracticeKit can't hear your guitar: it isn't allowed to use the microphone."
        case .noInput:
            "No sound input is connected. Connect your guitar to your Mac, or choose a microphone in Sound settings."
        case .inputStopped:
            "Your guitar's sound stopped. Check that your guitar is still connected to your Mac, then choose Turn Amp On."
        }
    }

    /// The System Settings pane that puts it right, and the button that
    /// opens it; nil when the fix is on the screen already.
    var settings: (title: String, url: URL)? {
        switch self {
        case .microphoneNotAllowed:
            URL(
                string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"
            )
            .map { ("Open Privacy Settings…", $0) }
        case .noInput:
            URL(string: "x-apple.systempreferences:com.apple.preference.sound?input")
                .map { ("Open Sound Settings…", $0) }
        case .inputStopped:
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
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: alignment, spacing: 8) {
            Text(problem.sentence)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
            if let settings = problem.settings {
                Button(settings.title) { openURL(settings.url) }
            }
        }
        // As wide as it's given, its lines at its own edge: a frame wider
        // than the sentence centered it, an indent nothing explained.
        .frame(maxWidth: .infinity, alignment: Alignment(horizontal: alignment, vertical: .center))
    }
}

#Preview("No input") {
    InputProblemView(problem: .noInput)
        .frame(width: 480)
        .padding()
}

#Preview("Microphone not allowed, centered") {
    InputProblemView(problem: .microphoneNotAllowed, alignment: .center)
        .frame(width: 480)
        .padding()
}

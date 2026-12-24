import Practice
import SwiftUI

/// During a session: Focus, Pause or Resume, Stop, Previous, and Next or
/// (on the last step) Finish and Save, as in the approved design. Where
/// the bar is narrow, Stop, Finish and Save and Next Step give up their
/// words in their turns (``BarFit``), their names kept for
/// VoiceOver and their help tags saying what they do. Otherwise a way to
/// start one.
struct SessionControls: View {
    let session: SessionModel?
    var fit = BarFit.whole
    let startSession: () -> Void

    var body: some View {
        if let session {
            controls(session)
                .fixedSize()
        } else {
            Button("Start a Session…", action: startSession)
        }
    }

    private func controls(_ session: SessionModel) -> some View {
        HStack(spacing: 6) {
            // Focus belongs to the session bar too (docs/design.md,
            // *Bottom of every screen*), not only the toolbar.
            Button(session.isFocused ? "Leave Focus" : "Focus", systemImage: "scope") {
                session.isFocused.toggle()
            }
            .labelStyle(.iconOnly)
            .help(session.isFocused ? "Leave Focus (⌘⇧F)" : "Focus (⌘⇧F)")
            Button(
                session.isPaused ? "Resume Session" : "Pause Session",
                systemImage: session.isPaused ? "play.circle" : "pause.circle"
            ) {
                session.togglePause()
            }
            .labelStyle(.iconOnly)
            .help(session.isPaused ? "Resume the session (⌥⌘P)" : "Pause the session (⌥⌘P)")
            stop(session)
            Button("Previous Step", systemImage: "chevron.backward") { session.previous() }
                .labelStyle(.iconOnly)
                .disabled(!session.canGoBack)
                .help("Previous step (⌘←)")
            onward(session)
        }
        .disabled(session.isEnded)
    }

    /// Stop, with its word until the bar has no room for it.
    private func stop(_ session: SessionModel) -> some View {
        Button {
            session.askToStop()
        } label: {
            if fit >= .stopIcon {
                Label("Stop", systemImage: "stop.circle").labelStyle(.iconOnly)
            } else {
                Label("Stop", systemImage: "stop.circle").labelStyle(.titleAndIcon)
            }
        }
        .accessibilityLabel("Stop Session")
        .help("Stop the session; what you practiced is kept (⌘.)")
    }

    /// Next Step, or Finish and Save on the last step, each shorter where
    /// the bar has no room for its words.
    @ViewBuilder
    private func onward(_ session: SessionModel) -> some View {
        if session.isOnLastStep {
            Button(fit >= .finish ? "Finish" : "Finish and Save", systemImage: "checkmark") {
                session.finish()
            }
            .labelStyle(.titleAndIcon)
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("Finish and Save")
            .help("Finish the session and save it")
        } else {
            Button {
                session.next()
            } label: {
                if fit >= .nextIcon {
                    Label("Next Step", systemImage: "chevron.forward").labelStyle(.iconOnly)
                } else {
                    Label("Next Step", systemImage: "chevron.forward").labelStyle(.titleAndIcon)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(!session.canGoForward)
            .help("Next step (⌘→)")
        }
    }
}

#Preview("On a step") {
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong)
    return SessionControls(session: flow.session, startSession: {})
        .padding()
}

#Preview("No session") {
    SessionControls(session: nil, startSession: {})
        .padding()
}

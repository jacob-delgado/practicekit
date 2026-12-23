import Practice
import SwiftUI

/// During a session: Focus, Pause or Resume, Stop, Previous, and Next or
/// (on the last step) Finish and Save, as in the approved design. Stop is
/// always there, with its word, however narrow the window. Otherwise a way
/// to start one.
struct SessionControls: View {
    let session: SessionModel?
    let startSession: () -> Void

    var body: some View {
        if let session {
            ViewThatFits(in: .horizontal) {
                controls(session, compact: false)
                controls(session, compact: true)
            }
        } else {
            Button("Start a Session…", action: startSession)
        }
    }

    private func controls(_ session: SessionModel, compact: Bool) -> some View {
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
            Button {
                session.askToStop()
            } label: {
                Label("Stop", systemImage: "stop.circle").labelStyle(.titleAndIcon)
            }
            .accessibilityLabel("Stop Session")
            .help("Stop the session; what you practiced is kept (⌘.)")
            Button("Previous Step", systemImage: "chevron.backward") { session.previous() }
                .labelStyle(.iconOnly)
                .disabled(!session.canGoBack)
                .help("Previous step (⌘←)")
            if session.isOnLastStep {
                Button(compact ? "Finish" : "Finish and Save", systemImage: "checkmark") {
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
                    if compact {
                        Label("Next Step", systemImage: "chevron.forward").labelStyle(.iconOnly)
                    } else {
                        Label("Next Step", systemImage: "chevron.forward")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!session.canGoForward)
                .help("Next step (⌘→)")
            }
        }
        .disabled(session.isEnded)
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

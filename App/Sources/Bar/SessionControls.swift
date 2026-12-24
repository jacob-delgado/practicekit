import AppKit
import Practice
import SwiftUI

/// During a session: Focus, Pause or Resume, Stop, Previous, and Next or
/// (on the last step) Finish and Save in its place, one width on every
/// step, as in the approved design. Where the window is narrow, Stop,
/// then Next Step, give up their words, and Finish and Save is Finish,
/// never a lone checkmark (``BarFit``), their names kept for VoiceOver
/// and their help tags saying what they do. Otherwise a way to start one.
struct SessionControls: View {
    let session: SessionModel?
    var fit = BarFit.whole
    let startSession: () -> Void
    /// When the click Finish last ignored happened, so it's ignored once.
    @State private var ignoredClickTime: TimeInterval?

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

    /// Stop, with its word until the window is too narrow for it.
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
    /// the window is too narrow for its words, and one width on every
    /// step, the wider of the two's, so nothing beside it moves as the
    /// last step comes or goes.
    @ViewBuilder
    private func onward(_ session: SessionModel) -> some View {
        if session.isOnLastStep {
            Button {
                finish(session)
            } label: {
                onwardLabel { finishLabel }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("Finish and Save")
            .help("Finish the session and save it")
        } else {
            Button {
                session.next()
            } label: {
                onwardLabel { nextLabel }
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel("Next Step")
            .disabled(!session.canGoForward)
            .help("Next step (⌘→)")
        }
    }

    /// `shown` laid over both onward labels, unseen, so the button is as
    /// wide as the wider, as the click's tempo holds its room.
    private func onwardLabel(@ViewBuilder _ shown: () -> some View) -> some View {
        ZStack {
            nextLabel.hidden()
            finishLabel.hidden()
            shown()
        }
    }

    /// Next Step, its icon alone where the window is narrow.
    @ViewBuilder
    private var nextLabel: some View {
        if fit >= .nextIcon {
            Label("Next Step", systemImage: "chevron.forward").labelStyle(.iconOnly)
        } else {
            Label("Next Step", systemImage: "chevron.forward").labelStyle(.titleAndIcon)
        }
    }

    /// Finish and Save, Finish where Next Step is its icon alone.
    private var finishLabel: some View {
        Label(fit >= .nextIcon ? "Finish" : "Finish and Save", systemImage: "checkmark")
            .labelStyle(.titleAndIcon)
    }

    /// Finishes, unless this is the second click of a double-click: as
    /// Finish takes Next Step's place under the pointer, a double-click
    /// on Next Step, the step before, would finish the session. The Mac
    /// counts the clicks by its double-click interval as they happen,
    /// however late the app reads them. A press that brings no event of
    /// its own, VoiceOver's or Voice Control's, finds the last one the
    /// app read: after a double-click this Finish never saw (two steps
    /// before the last, elsewhere in the app, or in the bar's other copy
    /// of these controls), one such press is dropped, and the next
    /// finishes.
    private func finish(_ session: SessionModel) {
        if let event = NSApp.currentEvent, [.leftMouseDown, .leftMouseUp].contains(event.type),
            event.clickCount > 1, event.timestamp != ignoredClickTime
        {
            ignoredClickTime = event.timestamp
            return
        }
        session.finish()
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

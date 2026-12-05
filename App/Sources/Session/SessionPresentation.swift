import Journal
import SwiftUI

/// What a window does for its session on every screen: the Session menu's
/// target, the clock ticking, the summary when it ends, the song paused and
/// goals checked first, and Focus kept to the session's screen.
struct SessionPresentation: ViewModifier {
    let flow: SessionFlow
    let today: TodayModel
    let person: Person?
    let player: PlayerModel?
    @Binding var selection: SidebarItem?

    func body(content: Content) -> some View {
        content
            .focusedSceneValue(\.session, flow.session)
            .task(id: flow.session.map(ObjectIdentifier.init)) { await flow.keepTime() }
            .onChange(of: flow.session?.isEnded == true) { _, isEnded in
                guard isEnded else { return }
                // The song stops under the summary, and goals this session
                // met count before it shows.
                if let player, player.isPlaying, player.song.relativePath == flow.session?.songPath
                {
                    player.togglePlay()
                }
                today.refresh(for: person)
            }
            .sheet(
                isPresented: Binding(
                    get: { flow.session?.isEnded == true }, set: { _ in })
            ) {
                if let session = flow.session {
                    SessionSavedSheet(model: session) { close() }
                }
            }
            .alert(
                "The Session Didn't Start",
                isPresented: Binding(
                    get: { flow.problem != nil }, set: { if !$0 { flow.problem = nil } })
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(flow.problem ?? "")
            }
            // Focus belongs to the session's screen: turning it on goes
            // there, and leaving the screen turns it off.
            .onChange(of: flow.session?.isFocused == true) { _, focused in
                if focused, selection != .today { selection = .today }
            }
            .onChange(of: selection) { _, selection in
                if selection != .today { flow.session?.isFocused = false }
            }
    }

    private func close() {
        flow.close()
        today.length = .unchosen
        today.refresh(for: person)
    }
}

import SwiftUI

/// Keeps ``ScaleListener`` to one click with the bar's: starting the bar's
/// click stops a sound that clicks, a new tempo is followed, and leaving
/// the screen stops whatever plays and gives the click back.
struct SharesTheClick: ViewModifier {
    let listener: ScaleListener
    let metronome: MetronomeModel

    func body(content: Content) -> some View {
        content
            .onChange(of: metronome.isRunning) { _, running in
                if running { listener.barClickStarted() }
            }
            .onChange(of: metronome.settings.tempoBPM) { _, tempo in
                listener.follow(tempoBPM: tempo)
            }
            .onDisappear { listener.stop(givingClickBackTo: metronome) }
    }
}

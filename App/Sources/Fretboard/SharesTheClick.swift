import SwiftUI

/// Keeps ``ScaleListener`` to one click with the bar's: starting the bar's
/// click stops a sound that clicks, a new tempo is followed, and leaving
/// the screen stops what it played and gives the click back.
struct SharesTheClick: ViewModifier {
    /// What leaving the screen stops.
    enum Leaving {
        /// Whatever plays.
        case anySound
        /// Only `scale`'s sound: the screen that takes its place may have
        /// just started its own, as a lesson's Hear button does turning
        /// Theory's Keys view to Modes.
        case soundOf(Hearable)
    }

    let listener: ScaleListener
    let metronome: MetronomeModel
    var leaving = Leaving.anySound

    func body(content: Content) -> some View {
        content
            .onChange(of: metronome.isRunning) { _, running in
                if running { listener.barClickStarted() }
            }
            .onChange(of: metronome.settings.tempoBPM) { _, tempo in
                listener.follow(tempoBPM: tempo)
            }
            .onDisappear {
                switch leaving {
                case .anySound:
                    listener.stop(givingClickBackTo: metronome)
                case .soundOf(let scale) where listener.scale == scale:
                    listener.stop(givingClickBackTo: metronome)
                case .soundOf:
                    // Another screen's sound, which plays on.
                    break
                }
            }
    }
}

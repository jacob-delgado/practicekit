#if DEBUG
    import Foundation

    /// The click's tempo before a UI test, as a person sets it: from
    /// `PRACTICEKIT_UI_TEST_CLICK_BPM=30`, 30 BPM, which the bar's Click
    /// Slower takes fourteen clicks to reach from 100. Slower and Faster
    /// keep tests of their own (`ClickUITests`).
    @MainActor
    enum UITestClick {
        static let variable = "PRACTICEKIT_UI_TEST_CLICK_BPM"

        /// Sets `metronome`'s tempo to the one the test asks for, as the
        /// Metronome window's slider and Tap Tempo set one: whole, within
        /// the tempos offered.
        static func chooseTempoIfAsked(on metronome: MetronomeModel) {
            guard let asked = ProcessInfo.processInfo.environment[variable].flatMap(Double.init)
            else { return }
            metronome.settings.chooseTempo(asked)
        }
    }
#endif

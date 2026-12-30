/// The timings' verdict on the screens' waits: each screen's median wait
/// on the main actor (its longest turn or the write after, whichever is
/// longer) against the bar, and the rows known to be over it, so a read
/// that slows past the bar, or a known one that grows, fails the run
/// rather than hide in the table.
struct TimingVerdict {
    /// The rows known to be over the bar on the timed decade, each with
    /// its median wait when it was listed, in milliseconds, and why.
    static let known: [String: Double] = [
        // What it remembers of every question and every card's box, read
        // in one turn as the quiz starts.
        "The quiz planner": 52.2,
        // The range's last turn (ProgressModel's `readFigures`) reads the
        // measures of getting better, the change history and the flash
        // card count in one turn: slicing them is a change to ProgressModel.
        "Progress, 30 Days": 172.0,
        // The same turn reads every flash card answer and quiz day ever,
        // 32,600 answers on the decade: a slice at a time is a change to
        // ProgressModel; a count kept as they are answered, to the shape.
        "Progress, All": 1149.4,
        // The week's sessions and each song's starting tempo, in one turn.
        "A report's starting tempos": 73.5,
        // A write a turn, each sized on those before it: one lands on a
        // busy stretch of days.
        "Updating the practice history": 80.1,
    ]

    /// How far past its known wait a row may come before it fails; the
    /// bar divided by it is the wait under which a known row is to come
    /// off the list. A quarter either way, as a run's medians on a Mac
    /// doing other work move by about that much.
    static let growthAllowed = 1.25

    /// The rows known to be over the bar, by screen.
    let known: [String: Double]

    /// The verdict with the rows known to be over the bar, by screen,
    /// ``known`` by default.
    init(known: [String: Double] = Self.known) {
        self.known = known
    }

    /// A row the verdict fails.
    enum Problem: Equatable {
        /// A screen over the bar, not known to be.
        case newlyOver(screen: String, milliseconds: Double)
        /// A known screen past its known wait and the growth allowed.
        case grew(screen: String, milliseconds: Double, known: Double)
        /// A known screen now well under the bar, to come off the list.
        case nowUnder(screen: String, milliseconds: Double)

        /// What happened, and what to do.
        var said: String {
            let bar = Int(JournalTimings.barMilliseconds)
            let allowed = Int(((TimingVerdict.growthAllowed - 1) * 100).rounded())
            switch self {
            case .newlyOver(let screen, let milliseconds):
                return "\(screen) waits \(Self.figure(milliseconds)) ms, over the bar of \(bar) "
                    + "ms: bring it under, or list it in TimingVerdict.known with why."
            case .grew(let screen, let milliseconds, let known):
                return "\(screen) waits \(Self.figure(milliseconds)) ms, past its known "
                    + "\(Self.figure(known)) ms and the \(allowed)% allowed: find what grew."
            case .nowUnder(let screen, let milliseconds):
                let under = Int(JournalTimings.barMilliseconds / TimingVerdict.growthAllowed)
                return "\(screen) waits \(Self.figure(milliseconds)) ms, well under the bar "
                    + "(under \(under) ms): take it off TimingVerdict.known."
            }
        }

        private static func figure(_ milliseconds: Double) -> String {
            String(format: "%.1f", milliseconds)
        }
    }

    /// Whether a run begun with the Mac's 1-minute load at `load`, on
    /// `cores` cores, is judged: not one begun busier than half its
    /// cores, as a wall clock on a Mac doing other work measures that
    /// work as much as the reads (the loop row took 33 ms at a load of
    /// 10, 109 at 71), and a quiet run's figures can't hold it.
    static func judges(loadAtStart load: Double, cores: Int) -> Bool {
        load <= Double(cores) / 2
    }

    /// What fails among `waits`, each screen's median wait in
    /// milliseconds; a known screen not timed, as a run narrowed to
    /// others leaves it, is left alone.
    func problems(in waits: [(screen: String, milliseconds: Double)]) -> [Problem] {
        waits.compactMap { screen, milliseconds in
            guard let known = known[screen] else {
                let isOver = milliseconds > JournalTimings.barMilliseconds
                return isOver ? .newlyOver(screen: screen, milliseconds: milliseconds) : nil
            }
            if milliseconds < JournalTimings.barMilliseconds / Self.growthAllowed {
                return .nowUnder(screen: screen, milliseconds: milliseconds)
            }
            guard milliseconds <= known * Self.growthAllowed else {
                return .grew(screen: screen, milliseconds: milliseconds, known: known)
            }
            return nil
        }
    }
}

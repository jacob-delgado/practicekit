import Coaching
import Journal
import Practice
import SwiftUI

/// Under the tempo chart once its song holds full speed (docs/design.md,
/// *Progress*): what is done, then the step left, which can only be the
/// first play of another day; once done, that the person can play the
/// song, with a button that marks it so until it is marked.
struct FullSpeedLine: View {
    let stage: FullSpeedStage
    let songName: String
    /// Whether the song is marked Able to Play or Mastered.
    let isMarked: Bool
    let markAbleToPlay: () -> Void

    private var inARow: String { "\(PracticeRules().cleanToPass) clean in a row" }
    /// Days of cold runs with the guitar off the method asks for.
    private var coldRunDaysNeeded: Int { PracticeRules().coldRunDaysToPass }

    var body: some View {
        switch stage {
        case .belowFullSpeed:
            EmptyView()
        case .atFullSpeed(let since, let days):
            VStack(alignment: .leading, spacing: 4) {
                TintedIconLabel.success(reached(since: since, coldRunDays: days))
                Text(next(coldRunDays: days))
            }
        case .ready:
            HStack(spacing: 12) {
                TintedIconLabel.success(
                    "You can play \(songName): \(inARow) at full speed, then a clean cold run on \(coldRunDaysNeeded) different days.",
                    systemImage: "checkmark.seal.fill")
                if !isMarked {
                    Button("Mark as Able to Play", action: markAbleToPlay)
                        .help("Move \(songName) to Able to Play")
                }
            }
        }
    }

    /// "First held at full speed on Dec 6. Day 1 of 2 counted.": the day,
    /// so a cold run that day, which came before it, isn't taken as
    /// missing; the first, not "since", as the line can drop after it; a
    /// day counted as the coach says it.
    private func reached(since: Date, coldRunDays days: Int) -> String {
        let day =
            Calendar.current.isDateInToday(since)
            ? "today" : "on \(since.formatted(.dateTime.month().day()))"
        let held = "First held at full speed \(day)."
        guard days > 0 else { return held }
        return held + " " + ColdRunMilestone.counted(day: days, of: coldRunDaysNeeded)
    }

    /// The step left, the days as the coach says them: a cold run is the
    /// day's first play, so it can't follow today's reps; how it is set up,
    /// in the band's key, as Key moved just for the song's tuning or capo
    /// counts too; a miss starts the days again (``FullSpeedStage``).
    private func next(coldRunDays days: Int) -> String {
        let left = ColdRunMilestone.stillToPlay(
            days: coldRunDaysNeeded - days, of: coldRunDaysNeeded)
        return
            "Last step: \(left). A session on the song sets the cold run up for you: full speed, "
            + "the band's key, the song's guitar off. A miss "
            + "\(ColdRunMissed.startsOver(needed: coldRunDaysNeeded))."
    }
}

#Preview("At full speed") {
    FullSpeedLine(
        stage: .atFullSpeed(since: .now, coldRunDays: 0), songName: "Morning Light",
        isMarked: false
    ) {}
    .frame(width: 812, alignment: .leading)
    .padding()
}

#Preview("One cold run with the guitar off") {
    FullSpeedLine(
        stage: .atFullSpeed(since: .now.addingTimeInterval(-3 * 86_400), coldRunDays: 1),
        songName: "Morning Light",
        isMarked: false
    ) {}
    .frame(width: 812, alignment: .leading)
    .padding()
}

#Preview("Ready, to mark") {
    FullSpeedLine(
        stage: .ready, songName: "Morning Light", isMarked: false
    ) {}
    .frame(width: 812, alignment: .leading)
    .padding()
}

#Preview("Ready, a long title, marked") {
    FullSpeedLine(
        stage: .ready,
        songName:
            "The Long Way Back Home Through the Valley (Live at the Village Hall, Acoustic)",
        isMarked: true
    ) {}
    .frame(width: 812, alignment: .leading)
    .padding()
}

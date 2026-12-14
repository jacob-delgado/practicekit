import Journal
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

    private var inARow: String { "\(AppSettings.rules.cleanToPass) clean in a row" }
    /// Days of cold runs with the guitar off the method asks for.
    private var coldRunDaysNeeded: Int { AppSettings.rules.coldRunDaysToPass }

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
                    "You can play \(songName): full speed, \(inARow), and clean cold runs with the song's guitar off on \(coldRunDaysNeeded) days.",
                    systemImage: "checkmark.seal.fill")
                if !isMarked {
                    Button("Mark as Able to Play", action: markAbleToPlay)
                        .help("Move \(songName) to Able to Play")
                }
            }
        }
    }

    /// "Full speed, 5 clean in a row since Dec 6, and 1 of 2 cold runs
    /// with the song's guitar off.": the day, so a cold run that day, which came
    /// before it, isn't taken as missing.
    private func reached(since: Date, coldRunDays days: Int) -> String {
        let day =
            Calendar.current.isDateInToday(since)
            ? "today" : since.formatted(.dateTime.month().day())
        let held = "Full speed, \(inARow) since \(day)"
        return days == 0
            ? "\(held)."
            : "\(held), and \(days) of \(coldRunDaysNeeded) cold runs with the song's guitar off."
    }

    /// The step left: a cold run is the day's first play, so it can't
    /// follow today's reps; a miss starts the days again
    /// (``FullSpeedStage``).
    private func next(coldRunDays days: Int) -> String {
        let left = coldRunDaysNeeded - days
        let when = left == 1 ? "on another day" : "on \(left) later days"
        return "Last step: \(when), make your cold run (the day's first play) clean at full "
            + "speed with the song's guitar off: turn on No guitar in the mixer, which turns off "
            + "everything but drums, bass and vocals too. "
            + "A miss starts the \(coldRunDaysNeeded) days over."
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

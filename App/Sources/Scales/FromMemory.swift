import Metronome
import Practice
import SwiftUI
import Theory

/// A passed scale played once from memory before the step's own work:
/// named, with no neck, sound or how-to to lean on.
struct ScaleCheckView: View {
    let step: ScaleStep
    /// Whether one more miss puts it back on the path to learn again.
    let nextMissSlips: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("From memory: \(step.title)").pageTitleStyle()
            Text(
                "Play it once up and down from memory, one note per click at \(step.reviewPart.tempoBPM ?? 80) BPM, then press Clean or Miss."
            )
            Text(Self.cleanOrMiss)
            Text(
                "A passed scale comes back like this in the days after it passes, so it stays learned. \(nextMissSlips ? Self.lastChance : "A miss only brings it back sooner.")"
            )
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// What one more miss does to a scale missed from memory last time.
    static let lastChance =
        "It was missed last time: miss it again and it goes back on the path to learn again."

    /// What a run from memory is judged by: the shape kept, not every
    /// note perfect.
    static let cleanOrMiss =
        "Clean: up and down without stopping, in the shape; one slipped note still counts. Miss: you stopped, lost the shape, or had to think where to go next."
}

/// A passed scale's minute of review: counted in by the click, its first
/// run from memory judged Clean or Miss, the rest played relaxed, with
/// nothing to count at its end.
struct ReviewMinuteView: View {
    @Bindable var model: ScaleModel
    let step: ScaleStep
    let minute: ReviewMinute
    /// The first run, from memory, once judged.
    let coldRun: Rep?
    @Environment(MetronomeModel.self) private var metronome
    /// The click's settings as it counts the minute in, kept here: the
    /// click lets go of them as the count-in ends, a moment before the
    /// minute starts, and would show the bar a change made meanwhile. Nil
    /// in a view rebuilt during the count-in, which reads the click's.
    @State private var countInSettings: MetronomeSettings?

    private static let clockFont = Font.system(size: 48, weight: .semibold).monospacedDigit()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(heading).font(.headline)
            Text(instructions).fixedSize(horizontal: false, vertical: true)
            if coldRun == nil {
                Text(ScaleCheckView.cleanOrMiss).fixedSize(horizontal: false, vertical: true)
            }
            clock
        }
        // A count-in cut short, by a pause, takes its clicks along.
        .onChange(of: model.isCountingIn) { _, isCountingIn in
            if !isCountingIn { metronome.endLeadIn() }
        }
    }

    private var tempo: Int { step.reviewPart.tempoBPM ?? 80 }

    /// A review keeps a passed scale; a recall closes a long day on the
    /// scale worked on, which may not be passed yet.
    private var heading: String {
        switch model.job {
        case .work: "Review: once from memory, then a relaxed minute"
        case .recall: "From memory, then phrases"
        }
    }

    private var instructions: String {
        guard coldRun == nil else {
            let home = step.scale.notes.first ?? ""
            let drone = "Select “A steady \(home) (a drone)” above to hold home under you."
            return switch model.job {
            case .work:
                "Now play it relaxed until the minute is up: up and down, then short phrases of your own, each ending on \(home), its home note. \(drone)"
            case .recall:
                "Now play short phrases of your own until the minute is up, each ending on \(home), its home note. \(drone)"
            }
        }
        let warning = model.nextMissSlips(step) ? " \(ScaleCheckView.lastChance)" : ""
        let then =
            switch model.job {
            case .work: "Then play it relaxed until the minute is up."
            case .recall: "Then play short phrases of your own until the minute is up."
            }
        return
            "The click counts you in at \(tempo) BPM. Play it once up and down from memory, one note per click, then press Clean or Miss. \(then)\(warning)"
    }

    @ViewBuilder
    private var clock: some View {
        switch minute {
        case .ready:
            // As the chord drill's minute starts: large, not prominent,
            // since Return is Clean.
            Button("Start the Minute") { countedIn { model.startReview(countIn: $0) } }
                .controlSize(.large)
                .help("The click counts you in, then a minute runs")
        case .countingIn:
            TimelineView(.periodic(from: .now, by: 0.05)) { context in
                countIn(at: context.date)
                    .onChange(of: context.date) { _, date in model.tick(date) }
            }
            Text("Counting in: start on the beat after the count.")
            underWay
        case .running, .held:
            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                clock(at: context.date)
                    .onChange(of: context.date) { _, date in model.tick(date) }
            }
            if case .held = minute { Text("Held while the session is paused.") }
            underWay
        case .over:
            if coldRun == nil {
                Text("Time. Was your run from memory clean? Press Clean or Miss.")
            } else {
                TintedIconLabel.success("Reviewed.")
            }
        }
    }

    /// Starts the click's count-in, and `start` the minute after it.
    private func countedIn(_ start: (_ countIn: TimeInterval) -> Void) {
        let countIn = metronome.leadIn()
        countInSettings = metronome.leadInSettings
        start(countIn)
    }

    /// The seconds left by `date`, read as the chord drill's clock reads
    /// them: "1:00", which VoiceOver says as "60 seconds left".
    private func clock(at date: Date) -> some View {
        let left = max(0, Int((minute.remaining(at: date) ?? 0).rounded(.up)))
        return Text(Duration.seconds(left).formatted(.time(pattern: .minuteSecond)))
            .font(Self.clockFont)
            .accessibilityLabel(left == 1 ? "1 second left" : "\(left) seconds left")
    }

    /// Stop and Restart, as the chord drill's minute has them; Restart
    /// once it is past its count-in, as nothing has been played before.
    private var underWay: some View {
        HStack {
            Button("Stop the Minute") { model.stopReview() }
                .help("End the minute without counting it")
            Button("Restart the Minute") { countedIn { model.restartReview(countIn: $0) } }
                .help("Start the minute over, counted in")
                .disabled(model.isCountingIn)
        }
    }

    /// The count-in's beat now, counted up as the click counts it, with
    /// the bar's beats: "3 of 4", which can't be read as a countdown.
    private func countIn(at date: Date) -> some View {
        let settings = countInSettings ?? metronome.leadInSettings ?? metronome.settings
        let beat = settings.leadInBeat(secondsLeft: minute.countInRemaining(at: date) ?? 0)
        return Text("\(beat) of \(settings.beatsPerBar)")
            .font(Self.clockFont)
            .accessibilityLabel("Counting in, beat \(beat) of \(settings.beatsPerBar)")
    }
}

/// How the last run from memory went, and what comes of it.
struct ColdRunResultLine: View {
    let result: ScaleModel.ColdRunResult
    /// The clean runs in a row that pass a part, for a slipped scale's.
    let cleanToPass: Int

    var body: some View {
        let said = result.said(cleanToPass: cleanToPass)
        Group {
            switch result {
            case .clean, .recalled(_, .clean):
                TintedIconLabel.success(said)
            case .missed, .recalled(_, .miss):
                TintedIconLabel(
                    title: said, systemImage: "arrow.counterclockwise.circle.fill", tint: .orange)
            case .slipped:
                TintedIconLabel(
                    title: said, systemImage: "arrow.uturn.backward.circle.fill", tint: .orange)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension ScaleModel.ColdRunResult {
    /// How the run from memory went, and what comes of it, in a sentence
    /// or two: shown under the step, and said to VoiceOver as it's marked.
    /// `cleanToPass` is the clean runs in a row that pass a part, for a
    /// slipped scale's.
    func said(cleanToPass: Int) -> String {
        switch self {
        case .clean(let step):
            "Clean from memory: \(step.titleInASentence) stays passed."
        case .missed(let step, let again, let nextMissSlips):
            "Missed from memory: you'll play \(step.titleInASentence) from memory again on \(again.formatted(.dateTime.weekday(.wide)))."
                + (nextMissSlips
                    ? " Miss it then too and it goes back on the path to learn again." : "")
        case .slipped(let step):
            "Missed twice in a row: \(step.titleInASentence) comes back for a refresher. Play the part below \(cleanToPass) clean in a row and it's passed again."
        case .recalled(_, .clean): "Clean from memory."
        case .recalled(_, .miss):
            "Missed from memory. Look over the shape below, then play the phrases."
        }
    }
}

extension ScaleStep {
    /// A minor pentatonic box 1: the path's first scale, for the previews.
    fileprivate static let aMinor = ScaleStep(
        Scale(key: PitchClass(9), type: .minorPentatonic), .number(1))
}

#Preview("Played from memory first") {
    ScaleCheckView(step: .aMinor, nextMissSlips: false)
        .frame(width: 652, alignment: .leading)
        .padding(24)
}

#Preview("From memory, missed last time") {
    ScaleCheckView(step: .aMinor, nextMissSlips: true)
        .frame(width: 652, alignment: .leading)
        .padding(24)
}

#Preview("How a run from memory went") {
    VStack(alignment: .leading, spacing: 12) {
        ColdRunResultLine(result: .clean(.aMinor), cleanToPass: 5)
        ColdRunResultLine(
            result: .missed(
                .aMinor, again: .now.addingTimeInterval(2 * 86_400), nextMissSlips: true),
            cleanToPass: 5)
        ColdRunResultLine(result: .slipped(.aMinor), cleanToPass: 5)
        ColdRunResultLine(result: .recalled(.aMinor, .clean), cleanToPass: 5)
        ColdRunResultLine(result: .recalled(.aMinor, .miss), cleanToPass: 5)
    }
    .frame(width: 652, alignment: .leading)
    .padding(24)
}

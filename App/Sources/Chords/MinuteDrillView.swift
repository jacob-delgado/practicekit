import Metronome
import Practice
import SwiftUI
import Theory

/// The one-minute changes drill on the chosen change: counted in with the
/// click's count-in, so the first change isn't lost; the minute counted
/// down, with Stop and Restart; then the clean changes, stepped or typed,
/// and saved.
struct MinuteDrillView: View {
    @Bindable var model: ChordStepModel
    /// The change's last and best ("Last 18, best 21"), nil before its
    /// first minute: said beside the count, to measure it against. Once
    /// it is saved the change's row above says it.
    let score: String?
    @Environment(MetronomeModel.self) private var metronome
    @State private var count = 0
    @State private var countEntry = FieldEntry.closed
    /// The click's settings as it counts the minute in, kept here: the
    /// click lets go of them as the count-in ends, a moment before the
    /// minute starts, and would show the bar a change made meanwhile. Nil
    /// in a view rebuilt during the count-in, which reads the click's.
    @State private var countInSettings: MetronomeSettings?

    private static let clockFont = Font.system(size: 48, weight: .semibold).monospacedDigit()

    var body: some View {
        Group {
            switch model.drill {
            case .none, .chosen(_, .ready):
                howTo
                // The next step, made to stand out by its size: a
                // prominent button reads as the default one, and Return
                // is Clean in a session.
                Button("Start the Minute") { countedIn { model.startDrill(countIn: $0) } }
                    .controlSize(.large)
            case .chosen(_, .countingIn):
                TimelineView(.periodic(from: .now, by: 0.05)) { context in
                    countIn(at: context.date)
                        .onChange(of: context.date) { _, date in model.tick(date) }
                }
                Text("Counting in: start after the count.")
                howTo
                underWay
            case .chosen(_, .running), .chosen(_, .held):
                TimelineView(.periodic(from: .now, by: 0.2)) { context in
                    clock(at: context.date)
                        .onChange(of: context.date) { _, date in model.tick(date) }
                }
                if case .chosen(_, .held) = model.drill {
                    Text("Held while the session is paused.")
                }
                howTo
                underWay
            case .chosen(_, .counting):
                counting
            case .chosen(_, .saved(let saved)):
                Text("Saved: \(saved == 1 ? "1 clean change" : "\(saved) clean changes").")
                Button("Another Minute") { countedIn { model.startDrill(countIn: $0) } }
            }
        }
        // A count-in cut short, by Stop or a pause, takes its clicks along.
        .onChange(of: model.isCountingIn) { _, isCountingIn in
            if !isCountingIn { metronome.endLeadIn() }
        }
    }

    /// Starts the click's count-in, and `start` the minute after it.
    private func countedIn(_ start: (_ countIn: TimeInterval) -> Void) {
        let countIn = metronome.leadIn()
        countInSettings = metronome.leadInSettings
        start(countIn)
    }

    /// The count-in's beat now, counted up as the click counts it, with
    /// the bar's beats: "3 of 4", which can't be read as a countdown.
    private func countIn(at date: Date) -> some View {
        let settings = countInSettings ?? metronome.leadInSettings ?? metronome.settings
        let beat = settings.leadInBeat(secondsLeft: model.drill.countInRemaining(at: date) ?? 0)
        return Text("\(beat) of \(settings.beatsPerBar)")
            .font(Self.clockFont)
            .accessibilityLabel("Counting in, beat \(beat) of \(settings.beatsPerBar)")
    }

    /// What a change is and its pace, which the click doesn't set, and
    /// what makes one clean: said until the minute is up.
    @ViewBuilder
    private var howTo: some View {
        if let change = model.drill.change {
            let (from, to) = (change.from.symbol, change.to.symbol)
            Text(
                "Strum once on each chord: \(from) to \(to) is one, back to \(from) is two. Not in time: as fast as it stays clean. The click only counts you in."
            )
            Text(
                "Lift and land your fingers together, as one shape, and look where they go before you move."
            )
            if let kept = keptDown(from: change.from, to: change.to) { Text(kept) }
            Text(Self.cleanMeans)
        }
    }

    /// The fingers both chosen shapes press alike, to keep down through
    /// the change: "Keep your first and middle fingers down: C and Am both
    /// press them where they are." Nil when there are none.
    private func keptDown(from: Chord, to: Chord) -> String? {
        guard let first = model.voicing(for: from), let second = model.voicing(for: to)
        else { return nil }
        let kept = first.fingersKept(into: second)
        guard !kept.isEmpty else { return nil }
        let names = kept.compactMap { [1: "first", 2: "middle", 3: "ring", 4: "little"][$0] }
            .formatted(.list(type: .and))
        let both = "\(from.symbol) and \(to.symbol) both press"
        return kept.count == 1
            ? "Keep your \(names) finger down: \(both) it where it is."
            : "Keep your \(names) fingers down: \(both) them where they are."
    }

    /// A change is clean when the chord changed to sounds whole: the
    /// strings it marks × are the only ones left silent.
    static let cleanMeans =
        "Clean: every string of the new chord rings (those marked × stay silent)."

    /// The seconds left by `date`, as a clock reads them: "1:00", which
    /// VoiceOver says as "60 seconds left".
    private func clock(at date: Date) -> some View {
        let left = max(0, Int((model.drill.remaining(at: date) ?? 0).rounded(.up)))
        return Text(Duration.seconds(left).formatted(.time(pattern: .minuteSecond)))
            .font(Self.clockFont)
            .accessibilityLabel(left == 1 ? "1 second left" : "\(left) seconds left")
    }

    /// Stop and Restart, while a minute is under way; Restart once it is
    /// past its count-in.
    private var underWay: some View {
        HStack {
            Button("Stop the Minute") { model.stopDrill() }
                .help("End the minute without counting it")
            Button("Restart the Minute") { countedIn { model.restartDrill(countIn: $0) } }
                .help("Start the minute over, counted in")
                // Nothing has been played yet to start over.
                .disabled(model.isCountingIn)
        }
    }

    /// How many clean changes, stepped with − and + or typed, and Save.
    @ViewBuilder
    private var counting: some View {
        Text("Time's up. How many clean changes?").font(.headline)
        if let score { Text("\(score).") }
        HStack {
            PlusMinus(
                names: .init(fewer: "Fewer Clean Changes", more: "More Clean Changes"),
                value: $count, range: 0...300
            ) {
                CountField(
                    title: "Clean changes", count: $count, range: 0...300,
                    text: count == 1 ? "1 clean change" : "\(count) clean changes",
                    entry: $countEntry)
            }
            // While the count is typed, Return sets it; then Return saves.
            Button("Save") { model.saveDrill(count) }
                .keyboardShortcut(.defaultAction)
                .disabled(countEntry.isOpen)
        }
    }
}

/// The drill on G to C, on an in-memory journal, after `setUp`.
@MainActor
private func minutePreview(
    score: String? = "Last 18, best 21", setUp: (ChordStepModel) -> Void
) -> some View {
    let library = PreviewLibrary.empty()
    let gToC = ChordChange(
        from: Chord(root: PitchClass(7), quality: .major),
        to: Chord(root: PitchClass(0), quality: .major))
    let journal = library.journal
    let model: ChordStepModel? =
        if let person = library.person {
            ChordStepModel(
                journal: journal, problems: library.problems.owned(by: nil), person: person,
                source: .pair(gToC), silent: true, pitchOfA: { .standard })
        } else {
            nil
        }
    if let model { setUp(model) }
    return VStack(alignment: .leading, spacing: 16) {
        if let model { MinuteDrillView(model: model, score: score) }
    }
    .environment(MetronomeModel(offline: true))
    .frame(width: 600, alignment: .leading)
    .padding(24)
}

#Preview("Ready, saying what a change is and its pace") {
    minutePreview { _ in }
}

#Preview("Counting in") {
    // A long count-in, so the preview holds it.
    minutePreview { $0.startDrill(countIn: 600) }
}

#Preview("Running, with Stop and Restart") {
    minutePreview { $0.startDrill() }
}

#Preview("Counting the clean changes") {
    minutePreview { model in
        model.startDrill(at: .now.addingTimeInterval(-61))
        model.tick()
    }
}

#Preview("Held while the session is paused") {
    minutePreview { model in
        model.startDrill(at: .now.addingTimeInterval(-18))
        model.hold()
    }
}

#Preview("A change's first minute over, with no last or best") {
    minutePreview(score: nil) { model in
        model.startDrill(at: .now.addingTimeInterval(-61))
        model.tick()
    }
}

#Preview("Saved") {
    minutePreview { model in
        model.startDrill(at: .now.addingTimeInterval(-61))
        model.tick()
        model.saveDrill(23)
    }
}

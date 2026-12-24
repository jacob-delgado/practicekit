import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// The display, like a music player's: what is on, how far along, and the
/// numbers a guitarist glances at.
struct BarDisplay: View {
    let player: PlayerModel?
    let session: SessionModel?
    @Environment(MetronomeModel.self) private var metronome
    /// How far a session's bar has given way: only at its last is the
    /// step's title cut at its tail, never its clock.
    var fit = BarFit.whole

    var body: some View {
        let panel = HStack(spacing: 12) {
            lines
            Figure(value: tempo.value, unit: "BPM", spoken: tempo.spoken)
            Figure(value: key, unit: "key", widestOf: keysLaidOut)
            if let session, session.step.countsReps {
                count(session)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
        if session == nil {
            // Wider by whatever room the bar has left, never narrower than
            // 160 points. With nothing playing there is no name to keep
            // whole, and the sentence has shorter forms of its own: 160
            // points in all, so nothing gives way for it.
            DisplayFrame(minimum: 160, fixed: player == nil ? 160 : nil) { panel }
                .accessibilityElement(children: .combine)
        } else {
            panel.accessibilityElement(children: .combine)
        }
    }

    /// How much of a song's name the click gives way to, down to its
    /// button: a name of about 20 characters whole, the click's tempo
    /// being in the Metronome window and on ⌘K (docs/design.md, *Bottom
    /// of every screen*).
    private static let nameBeforeTheClick: CGFloat = 120

    /// How much of a song's name the song's volume and the rig's controls
    /// give way to: past it the name is cut before them, as a person
    /// playing along needs the guitar's level and Stop at hand. Little
    /// enough that a long name leaves them whole at 922 and 1024 points,
    /// whatever the key's room, with a starting rig's name as measured
    /// ("Clean", "Crunch"): a rig renamed longer costs its controls at 922
    /// whatever the song's name.
    private static let nameBeforeTheRest: CGFloat = 80

    /// The title, the strip and the clock or position. In a session, each
    /// line in its longest form that fits, and the display as wide as the
    /// wider of them, the strip spanning it: the step's name and clock are
    /// what a person in a session reads most, so the bar gives its room to
    /// them before it shortens the buttons' words. Otherwise as wide as
    /// the display, and as wide as the song's name up to the room the
    /// bar's parts give it, whatever the lines under it say.
    @ViewBuilder
    private var lines: some View {
        // Not an AnyLayout, which, made afresh as the clock ticks, is a
        // new layout each second, which lays the whole bar out again.
        if session == nil {
            FirstLineSetsWidth(
                ideal: Self.nameBeforeTheRest, widest: Self.nameBeforeTheClick, spacing: 4
            ) { rows }
        } else {
            StripSpansLines(spacing: 4) { rows }
        }
    }

    @ViewBuilder
    private var rows: some View {
        titleLine
            .font(.callout.weight(.semibold)).lineLimit(1)
            // VoiceOver hears the whole title, however short it shows.
            .accessibilityLabel(title)
        Strip(segments: segments)
            .frame(height: 5)
            .accessibilityHidden(true)
        Group {
            if session == nil {
                ZStack(alignment: .leading) {
                    Self.shortestDetails
                    detail
                }
            } else {
                detail
            }
        }
        .font(.caption)
        .lineLimit(1)
    }

    /// The line under a song's name in its shortest forms, unseen, under
    /// it: the lines are never narrower than the widest of them
    /// (``FirstLineSetsWidth``), so a short name leaves "Can't play." and
    /// "Loading…" whole. All of them whatever the song's phase, so the bar
    /// holds still as a song loads and plays, or can't.
    private static var shortestDetails: some View {
        ZStack {
            Text("Can't play.")
            Text("Loading…")
            Text(verbatim: "0:00").monospacedDigit()
        }
        .fixedSize()
        .hidden()
        .accessibilityHidden(true)
    }

    /// In a session the step's title whole, "Step 2 of 6: Cold run", or
    /// the step's name alone, never cut until the bar has nothing else
    /// to give (``BarFit/titleCut``). With nothing playing, "Nothing
    /// playing", or "No song" where it doesn't fit, never "Nothing pl…":
    /// the display keeps to its 160 points there, so the click keeps its
    /// − and +.
    @ViewBuilder
    private var titleLine: some View {
        if session != nil {
            ViewThatFits(in: .horizontal) {
                Text(title)
                if fit >= .titleCut {
                    Text(shortTitle)
                } else {
                    Text(shortTitle).fixedSize()
                }
            }
        } else if player == nil {
            ViewThatFits(in: .horizontal) {
                Text(title)
                Text("No song")
            }
        } else {
            Text(title)
        }
    }

    /// The step's count of clean in a row, where a run marked goes
    /// toward it (``CoachStage/countsCleanInARow``), as the coach shows
    /// it: "0 clean" after a clean cold run read as the Clean not taken,
    /// so it says "0 of 5" over "in a row", which VoiceOver hears as the
    /// dots say it. Before the day's cold run is marked, the cold run in
    /// its place, as "0 of 5" read as the cold run one of the five; where
    /// a run goes toward no count, or while the step's song can't play and
    /// Return takes none, nothing, and nothing said. Paused, the count
    /// stays, as the runs go on from it. Its place stays as wide either
    /// way, so the bar holds still as the step's stage changes.
    @ViewBuilder
    private func count(_ session: SessionModel) -> some View {
        let stage = session.coachStage
        let takesRuns = !session.stepSongBlocksRuns
        let inARow = Figure(
            value: "\(session.streak) of \(session.coach.target)", unit: "in a row",
            spoken: GateCoach.count(clean: session.streak, of: session.coach.target))
        if stage.countsCleanInARow, takesRuns {
            inARow
        } else {
            ZStack {
                inARow.hidden().accessibilityHidden(true)
                if stage == .firstRun(.cold), takesRuns {
                    Figure(value: "Cold", unit: "run", spoken: "Cold run")
                }
            }
        }
    }

    private var title: String {
        if let session {
            return
                "Step \(session.index + 1) of \(session.kinds.count): \(session.stepTitle)"
        }
        return player?.song.name ?? "Nothing playing"
    }

    /// The title in fewer whole words: in a session, the step's name alone.
    private var shortTitle: String { session?.stepTitle ?? title }

    @ViewBuilder
    private var detail: some View {
        if let session, let remaining = session.stepRemaining {
            // The step's time alone where the session's doesn't fit, never
            // "Session 0:01… 4:59", which reads as a range.
            let countdown = StepCountdown(
                remaining: remaining, mayRunOver: session.stepMayRunOver)
            // Laid out as past the step's time, "−0:00", whether it is or
            // not, so a step running over widens nothing around it.
            let overTime = "−" + StepsPanel.clock(abs(remaining))
            let steadyCountdown = countdown.fixedSize()
                .laidOut(as: Text(Self.steady(overTime)).monospacedDigit())
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    let clock = StepsPanel.clock(session.elapsed)
                    Self.ticking(
                        Text("Session \(clock), step"),
                        steadyAs: Text("Session \(Self.steady(clock)), step"))
                    steadyCountdown
                }
                HStack(spacing: 4) {
                    Text("Step")
                    steadyCountdown
                }
                .fixedSize()
            }
        } else if let session {
            notTimed(session)
        } else if let player, player.durationSeconds > 0 {
            let position = WaveformView.clock(player.positionSeconds)
            let length = WaveformView.clock(player.durationSeconds)
            // The position alone where both don't fit, never a length cut
            // mid-number: the strip above shows how far through it is, and
            // VoiceOver, which reads the text shown, still hears the length.
            // Even digits, so the line doesn't shift as they tick.
            ViewThatFits(in: .horizontal) {
                Self.ticking(
                    Text("\(position) of \(length)"),
                    steadyAs: Text("\(Self.steady(position)) of \(Self.steady(length))"))
                Self.ticking(
                    Text(position).accessibilityLabel("\(position) of \(length)"),
                    steadyAs: Text(Self.steady(position)))
            }
        } else if let player {
            notPlayable(player)
        } else {
            // Fewer whole words where it doesn't fit, not "Choose a song in
            // the sidebar to…".
            ViewThatFits(in: .horizontal) {
                Text("Choose a song in the sidebar to play it here.")
                Text("Choose a song in the sidebar.")
                Text("Choose a song.")
            }
        }
    }

    /// A song open with nothing to play yet, as its page says it: loading,
    /// or unable to play and what to do, true wherever the bar is, its
    /// page away or not (the page's Try Again isn't in the bar), in fewer
    /// whole words where it doesn't fit.
    @ViewBuilder
    private func notPlayable(_ player: PlayerModel) -> some View {
        switch player.phase {
        case .failed(.tracksUnreadable):
            ViewThatFits(in: .horizontal) {
                Text("Can't play: open the song to try again.")
                Text("Can't play: open it.")
                Text("Can't play.")
            }
        case .failed(.soundUnavailable):
            ViewThatFits(in: .horizontal) {
                Text("Can't play: check Sound settings.")
                Text("Can't play.")
            }
        case .loading, .ready:
            // Ready comes with the song's length, so only a song loading
            // is here.
            ViewThatFits(in: .horizontal) {
                Text("Loading the song…")
                Text("Loading…")
            }
        }
    }

    /// Tune, which isn't timed, so the session's time stands still on it:
    /// said, so it never reads as stuck, with the session's time once
    /// practice has begun, leaving "tuning" to the title, which says
    /// Tune; "Not timed" alone where that doesn't fit, and nothing where
    /// neither does, never "Not t…". VoiceOver hears it all.
    private func notTimed(_ session: SessionModel) -> some View {
        let hasBegun = session.elapsed >= 1
        let clock = StepsPanel.clock(session.elapsed)
        let spoken =
            hasBegun
            ? "Session \(StepsPanel.spoken(session.elapsed)), tuning, not timed"
            : "Tuning, not timed"
        return ViewThatFits(in: .horizontal) {
            if hasBegun {
                Self.ticking(
                    Text("Session \(clock) · not timed"),
                    steadyAs: Text("Session \(Self.steady(clock)) · not timed"))
            } else {
                Text("Tuning · not timed")
            }
            Text("Not timed")
            Text(verbatim: "")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isStaticText)
    }

    /// `live`, which ticks as it runs, laid out as `steady`, the same with
    /// every digit a 0 (``steady(_:)``), as wide in even digits: the bar is
    /// laid out again only when the count of digits changes, not every
    /// second.
    private static func ticking(_ live: Text, steadyAs steady: Text) -> some View {
        live.monospacedDigit().fixedSize().laidOut(as: steady.monospacedDigit())
    }

    /// `text` with every digit a 0.
    private static func steady(_ text: String) -> String {
        String(text.map { $0.isNumber ? "0" : $0 })
    }

    /// Session steps done, on and to come; or how far the song has played.
    private var segments: [Strip.Segment] {
        if let session {
            return session.kinds.indices.map { index in
                index < session.index ? .done : index == session.index ? .current : .later
            }
        }
        guard let player, player.durationSeconds > 0 else { return [.later] }
        return [.fraction(player.positionSeconds / player.durationSeconds)]
    }

    /// The song's tempo as it plays, but in a step with a tempo of its
    /// own, the step's click's until the song plays on its beats: that
    /// tempo is the step's exercise, and a narrow bar leaves the click
    /// only its button. With no song in the window, the click's, the
    /// tempo a person plays to, as the click beside it holds it
    /// (``Click``): another window's song's own click, or the metronome.
    /// The click's is said as the click's, "Click at 80 BPM", apart from
    /// a song's, and shown only while it clicks or the step has a tempo
    /// of its own, so a step without one, Tune or Rest, shows none left
    /// from the step before.
    private var tempo: (value: String, spoken: String?) {
        let click = Click(metronome: metronome, focused: player)
        if let player, click.handOff.showsTheSongsClick || metronome.stepTempoBPM == nil {
            return (player.playingTempoBPM.map { "\($0)" } ?? "–", nil)
        }
        guard click.isRunning || metronome.stepTempoBPM != nil else { return ("–", nil) }
        if click.handOff.showsTheSongsClick, let song = click.player {
            guard let bpm = song.clickTempoBPM else { return ("–", nil) }
            return ("\(bpm)", "Click at about \(bpm) BPM")
        }
        let bpm = Int(metronome.settings.tempoBPM.rounded())
        return ("\(bpm)", "Click at \(bpm) BPM")
    }

    private var key: String {
        guard let player else { return "–" }
        return player.heardKey.short
    }

    /// Outside a session, every form the key takes as the song is moved,
    /// so moving it never changes the click, the song's volume or the
    /// rig's controls while it plays. A session's forms follow the
    /// window's width alone, so there it is as wide as it says.
    private var keysLaidOut: [String] {
        guard session == nil, let player else { return [] }
        return player.heardKey.shortFormsAtEveryShift
    }
}

/// A number with its unit under it.
private struct Figure: View {
    let value: String
    let unit: String
    /// What VoiceOver hears, where the value and unit read otherwise.
    var spoken: String?
    /// The values it may show, as wide as the widest of, so a change of
    /// value never moves the bar's other parts.
    var widestOf: [String] = []

    var body: some View {
        let figure = VStack(spacing: 0) {
            ZStack {
                ForEach(widestOf, id: \.self) { Text($0).hidden().accessibilityHidden(true) }
                Text(value)
            }
            .font(.callout.weight(.bold)).monospacedDigit()
            Text(unit).font(.caption2)
        }
        .frame(minWidth: 34)
        // Each on its own line, never wrapped again or hyphenated, as
        // "Orig-inal" was.
        .fixedSize()
        .accessibilityElement(children: .combine)
        if let spoken {
            figure.accessibilityLabel(spoken)
        } else {
            figure
        }
    }
}

/// A row of segments: done, current and later steps, or one bar filling.
private struct Strip: View {
    enum Segment: Equatable {
        case done, current, later
        case fraction(Double)
    }

    let segments: [Segment]

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .done: Capsule().fill(.tint)
                    case .current: Capsule().fill(.tint.opacity(0.5))
                    case .later: Capsule().fill(.quaternary)
                    case .fraction(let value):
                        ZStack(alignment: .leading) {
                            Capsule().fill(.quaternary)
                            Capsule().fill(.tint)
                                .frame(width: geometry.size.width * min(max(value, 0), 1))
                        }
                    }
                }
            }
        }
    }
}

#Preview("A song open") {
    BarDisplay(player: .preview(), session: nil)
        .environment(MetronomeModel(offline: true))
        .frame(width: 400)
        .padding()
}

#Preview("No song open, the click's tempo") {
    BarDisplay(player: nil, session: nil)
        .environment(MetronomeModel(offline: true))
        .frame(width: 400)
        .padding()
}

#Preview("A session's step") {
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong)
    return BarDisplay(player: .preview(), session: flow.session)
        .environment(MetronomeModel(offline: true))
        .frame(width: 400)
        .padding()
}

#Preview("The cold run, then the count: the song's, a review's loop") {
    VStack(alignment: .leading) {
        sessionDisplay(on: .song)
        sessionDisplay(on: .song) { session in
            for _ in 1...3 { session.record(.clean) }
        }
        sessionDisplay(on: .review) { session in
            missedThenStopped(session)
            session.record(.clean)
        }
    }
}

#Preview("Runs toward no count: none shown") {
    VStack(alignment: .leading) {
        // The cold run's own step, its run played.
        sessionDisplay(on: .song, drills: [.warmUp, .changes]) { $0.record(.clean) }
        sessionDisplay(on: .scale, drills: [.warmUp, .scale], passedFirstScale: true)
        sessionDisplay(on: .review)
        sessionDisplay(on: .review) { $0.record(.clean) }
        sessionDisplay(on: .review) { session in
            missedThenStopped(session)
            for _ in 1...3 { session.record(.clean) }
        }
    }
}

/// A review's run through missed, and stopped: on to loop where it
/// slipped.
@MainActor
private func missedThenStopped(_ session: SessionModel) {
    session.record(.miss)
    // As the question shows a moment after it appears, taking answers.
    session.questionGate = .open
    session.answer(.ended(.stopped))
}

/// The display of a 15-minute session on Harbor Road with `drills`, on
/// its first `kind` step after `act`, at the width the bar gives it; the
/// path's first scale passed yesterday when `passedFirstScale`, so the
/// scale is played from memory first.
@MainActor
private func sessionDisplay(
    on kind: StepKind, drills: [Drill.Slot] = [.warmUp], passedFirstScale: Bool = false,
    _ act: (SessionModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    if passedFirstScale, let person = library.person {
        let scale = ScalePath.beginner[0]
        let parts = Set(scale.gate.map(\.rawValue))
        library.problems.attempt(.notSaved("the preview's passed scale")) {
            for part in parts {
                try library.journal.pass(
                    part, of: scale.id, allParts: parts, for: person, at: .now - 86_400)
            }
        }
    }
    let flow = SessionFlow.preview(library, song: PreviewLibrary.typicalSong, drills: drills)
    if let session = flow.session {
        session.go(to: session.kinds.firstIndex(of: kind) ?? 0)
        act(session)
    }
    return BarDisplay(player: .preview(), session: flow.session)
        .environment(MetronomeModel(offline: true))
        .fixedSize()
        .padding(8)
}

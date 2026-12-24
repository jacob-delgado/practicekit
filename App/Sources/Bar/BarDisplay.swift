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
            Figure(value: key, unit: "key")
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
            panel
                .frame(
                    minWidth: 160, idealWidth: player == nil ? 160 : nil,
                    maxWidth: .infinity
                )
                .accessibilityElement(children: .combine)
        } else {
            panel.accessibilityElement(children: .combine)
        }
    }

    /// How much of a song's name the bar keeps before the click, the
    /// song's volume and the rig's controls give way: a shorter name
    /// whole, a longer one cut short past it, as the click matters more
    /// than a long name's end (docs/design.md, *Bottom of every screen*).
    private static let nameShownWhole: CGFloat = 160

    /// The title, the strip and the clock or position. In a session, each
    /// line in its longest form that fits, and the display as wide as the
    /// wider of them, the strip spanning it: the step's name and clock are
    /// what a person in a session reads most, so the bar gives its room to
    /// them before it shortens the buttons' words. Otherwise as wide as
    /// the display, ideally as wide as the song's name, up to
    /// ``nameShownWhole``.
    @ViewBuilder
    private var lines: some View {
        // Not an AnyLayout, which, made afresh as the clock ticks, is a
        // new layout each second, which lays the whole bar out again.
        if session == nil {
            IdealWidthUpTo(Self.nameShownWhole) {
                VStack(alignment: .leading, spacing: 4) { rows }
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            }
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
        detail
            .font(.caption)
            .lineLimit(1)
    }

    /// In a session the step's title whole, "Step 2 of 6: Cold run", or
    /// the step's name alone, never cut until the bar has nothing else
    /// to give (``BarFit/titleCut``).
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
    /// a run goes toward no count, nothing, and nothing said. Its place
    /// stays as wide either way, so the bar holds still as the step's
    /// stage changes.
    @ViewBuilder
    private func count(_ session: SessionModel) -> some View {
        let stage = session.coachStage
        let inARow = Figure(
            value: "\(session.streak) of \(session.coach.target)", unit: "in a row",
            spoken: GateCoach.count(clean: session.streak, of: session.coach.target))
        if stage.countsCleanInARow {
            inARow
        } else {
            ZStack {
                inARow.hidden().accessibilityHidden(true)
                if stage == .firstRun(.cold) {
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
}

/// Lines one under another, as wide as the widest of them, each counted
/// no wider than its ideal: the strip, which takes any width, counts as
/// its ideal, and spans the lines as it is laid out. A Grid with the
/// strip's width unsized laid out the same, but laid the whole bar out
/// again each second as the clock drawn over it ticked; so would a
/// layout value marking the strip, read from lines made afresh as it
/// ticks.
private struct StripSpansLines: Layout {
    let spacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        let width = width(in: proposal, of: subviews)
        let heights = subviews.map {
            $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        return CGSize(width: width, height: heights.reduce(0, +) + gaps(subviews))
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let lineProposal = ProposedViewSize(width: bounds.width, height: nil)
        var top = bounds.minY
        for subview in subviews {
            subview.place(
                at: CGPoint(x: bounds.minX, y: top), anchor: .topLeading,
                proposal: lineProposal)
            top += subview.sizeThatFits(lineProposal).height + spacing
        }
    }

    /// The widest of the lines in the width `proposal` offers, each no
    /// wider than its ideal.
    private func width(in proposal: ProposedViewSize, of subviews: Subviews) -> CGFloat {
        subviews.map { subview in
            min(
                subview.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).width,
                subview.sizeThatFits(.unspecified).width)
        }
        .max() ?? 0
    }

    private func gaps(_ subviews: Subviews) -> CGFloat {
        spacing * CGFloat(max(subviews.count - 1, 0))
    }
}

/// Its view as wide as it's offered, its ideal width its own up to `cap`:
/// a song's name whole up to that, for the bar's parts to give way to,
/// and no more.
private struct IdealWidthUpTo: Layout {
    let cap: CGFloat

    init(_ cap: CGFloat) {
        self.cap = cap
    }

    func sizeThatFits(
        proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(proposal)
        guard proposal.width == nil else { return size }
        return CGSize(width: min(size.width, cap), height: size.height)
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        subviews.first?.place(
            at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
}

/// A number with its unit under it.
private struct Figure: View {
    let value: String
    let unit: String
    /// What VoiceOver hears, where the value and unit read otherwise.
    var spoken: String?

    var body: some View {
        let figure = VStack(spacing: 0) {
            Text(value).font(.callout.weight(.bold)).monospacedDigit()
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

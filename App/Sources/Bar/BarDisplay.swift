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
            Figure(value: tempo.value, unit: "BPM", spoken: tempo.spoken, help: tempo.help)
            Figure(
                value: key, unit: "key", spoken: key == Self.none ? "No key" : nil,
                widestOf: keysLaidOut)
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
                .accessibilityIdentifier(Self.identifier)
        } else {
            panel.accessibilityElement(children: .combine)
                .accessibilityIdentifier(Self.identifier)
        }
    }

    /// Named for the accessibility audit, which leaves the display's
    /// contrast, on the bar's translucent material, measured against
    /// whatever is behind the window (AccessibilityAudit.swift).
    private static let identifier = "BarDisplay"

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
        strip
            .frame(height: 5)
            .accessibilityHidden(true)
        detailLine
    }

    /// Session steps done, on and to come; or how far the song has
    /// played, drawn by a view of its own (``PlayedStrip``).
    @ViewBuilder
    private var strip: some View {
        if let session {
            Strip(
                segments: session.kinds.indices.map { index in
                    index < session.index ? .done : index == session.index ? .current : .later
                })
        } else if let player, player.durationSeconds > 0 {
            PlayedStrip(player: player)
        } else {
            Strip(segments: [.later])
        }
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

    /// The step's count of clean in a row, wherever the coach shows it
    /// (``SessionModel/showsCleanInARow``): "0 clean" after a clean cold
    /// run read as the Clean not taken, so it says "0 of 5" over "in a
    /// row", which VoiceOver hears as the dots say it. Before the day's
    /// cold run is marked, the cold run in its place, as "0 of 5" read as
    /// the cold run one of the five, while the coach asks for it; where a
    /// run goes toward no count, or the step asks for no runs as its song
    /// can't play (``SessionModel/asksForRuns``), nothing, and nothing
    /// said. Paused, the count stays, as the runs go on from it. Its place
    /// stays as wide either way, so the bar holds still as the step's
    /// stage changes.
    @ViewBuilder
    private func count(_ session: SessionModel) -> some View {
        let inARow = Figure(
            value: "\(session.streak) of \(session.coach.target)", unit: "in a row",
            spoken: GateCoach.count(clean: session.streak, of: session.coach.target))
        if session.showsCleanInARow {
            inARow
        } else {
            ZStack {
                inARow.hidden().accessibilityHidden(true)
                if session.asksForRuns, session.coachStage == .firstRun(.cold) {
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
    private var tempo: SaidFigure {
        let click = Click(metronome: metronome, focused: player)
        if let player, click.handOff.showsTheSongsClick || metronome.stepTempoBPM == nil {
            return songsTempo(of: player)
        }
        guard click.isRunning || metronome.stepTempoBPM != nil else { return Self.noTempo }
        if click.handOff.showsTheSongsClick, let song = click.player {
            guard let bpm = song.clickTempoBPM else { return Self.noTempo }
            return SaidFigure(value: "\(bpm)", spoken: "Click at about \(bpm) BPM")
        }
        let bpm = Int(metronome.settings.tempoBPM.rounded())
        return SaidFigure(value: "\(bpm)", spoken: "Click at \(bpm) BPM")
    }

    /// The song's tempo as it plays: with "about" while it is estimated,
    /// as everywhere else it shows, said and in the help tag, as the
    /// figure has no room for the word.
    private func songsTempo(of player: PlayerModel) -> SaidFigure {
        guard let bpm = player.playingTempoBPM else { return Self.noTempo }
        let certainty = player.tempoCertainty
        let help =
            certainty == .estimated
            ? "The song's tempo, estimated: check it with Song Tempo (⌥⌘B)" : nil
        return SaidFigure(value: "\(bpm)", spoken: certainty.said(bpm), help: help)
    }

    /// A figure's value, what VoiceOver hears for it, and its help tag.
    private struct SaidFigure {
        let value: String
        let spoken: String?
        var help: String?
    }

    /// No tempo: a dash, said in words rather than as a dash and "BPM".
    private static let noTempo = SaidFigure(value: none, spoken: "No tempo")
    /// What a figure shows with nothing to show.
    private static let none = "–"

    private var key: String {
        guard let player else { return Self.none }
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
    /// Its help tag, if it has one.
    var help: String?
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
        .help(help ?? "")
        if let spoken {
            figure.accessibilityLabel(spoken)
        } else {
            figure
        }
    }
}

/// How far the song has played, as one bar filling: a view of its own,
/// as the play position it reads moves about thirty times a second, so
/// only the strip is drawn again as it does, never the display.
private struct PlayedStrip: View {
    let player: PlayerModel

    var body: some View {
        Strip(segments: [.fraction(player.positionSeconds / player.durationSeconds)])
    }
}

/// A row of segments: done, current and later steps, or one bar filling.
/// What is behind, the steps done and a song's played part, filled in
/// the label color; what is to come outlined in it, so the part played
/// stands out against the display itself; the step on in the accent
/// color, as the Mac marks a selection, and taller and outlined in the
/// label color, so it stands out by its shape whatever the accent.
///
/// Each part meets the 3:1 a graphic that carries meaning needs against
/// the display's own ground, #F3F3F3 light and #292929 dark, measured in
/// Retina renders of the previews "A session's step" and "The cold run,
/// then the count" (2026-12-28): the fill and the outline 13.8:1 and
/// 10.8:1; the step on's fill, the blue accent, 5.3:1 and 4.3:1, and its
/// outline 17.2:1 and 12.4:1; with the yellow accent ("A session's
/// step, a yellow accent") its fill 1.4:1, its outline 14.8:1. At 1x a
/// 1-point line set off half a point drew two rows of pixels at 3.0:1
/// (an `ImageRenderer` render at scale 1), so there a line is a point
/// and a half, one row whole at 13.8:1. The quaternary gray the empty
/// track was drawn in measured 1.8:1, the secondary gray 2.4:1 in the
/// light, and the step on, at half the accent, about 2:1.
private struct Strip: View {
    enum Segment: Equatable {
        case done, current, later
        case fraction(Double)
    }

    let segments: [Segment]
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 2) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .done: Capsule().fill(.primary)
                    case .current: current
                    case .later: toCome
                    case .fraction(let value):
                        ZStack(alignment: .leading) {
                            toCome
                            Capsule().fill(.primary)
                                .frame(width: geometry.size.width * min(max(value, 0), 1))
                        }
                    }
                }
            }
        }
    }

    /// The step on, taller than the rest and outlined in the label
    /// color, so it stands out by its shape, in grayscale too, and its
    /// edge holds 3:1 whatever the accent: a yellow or graphite accent
    /// fills it all but as light as the display. Into the lines' spacing,
    /// so the strip keeps its height.
    private var current: some View {
        Capsule().fill(.tint)
            .overlay(Capsule().strokeBorder(.primary, lineWidth: lineWidth))
            .padding(.vertical, -2)
    }

    private var toCome: some View {
        Capsule().strokeBorder(.primary, lineWidth: lineWidth)
    }

    /// A point's line on a 1x screen falls across two pixels at half
    /// strength where the bar sets the strip off a whole point; a point
    /// and a half always covers one pixel whole.
    private var lineWidth: CGFloat { displayScale > 1 ? 1 : 1.5 }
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

#Preview("A session's step, a yellow accent") {
    let flow = SessionFlow.preview(PreviewLibrary.practiced(), song: PreviewLibrary.typicalSong)
    return BarDisplay(player: .preview(), session: flow.session)
        .environment(MetronomeModel(offline: true))
        .frame(width: 400)
        .padding()
        // The Mac's yellow accent, all but as light as the display: the
        // step on stands out by its shape and outline.
        .tint(.yellow)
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

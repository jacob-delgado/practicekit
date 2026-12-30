import Coaching
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// Cold run, then clean in a row; help when it is not going well.
struct CoachView: View {
    /// The help's identity, to bring it into view when it opens.
    static let helpID = "Help"
    /// The song step's player, which the help's suggestions act on.
    @FocusedValue(\.player) private var player
    let model: SessionModel

    var body: some View {
        let stage = model.coachStage
        VStack(alignment: .leading, spacing: 10) {
            PartMissedMostLine(model: model)
            switch stage {
            case .scaleFromMemory:
                // The step above says what Clean is from memory: the
                // shape kept, not a song's every note.
                Text("From memory: one run, judged on its own. It isn't one of the clean in a row.")
            case .freePlay:
                // The scale's page says how to play it; no run is marked
                // in the minute, so no dots and no marks.
                Text(Self.freePlayLine(onLastStep: model.isOnLastStep))
                    .fixedSize(horizontal: false, vertical: true)
            case .runThrough(let wait):
                // A review's run, and how a missed one went: answers, not
                // reps.
                RunThroughCoach(model: model, wait: wait)
            case .firstRun(let first):
                // Nothing asked of a song that can't play: its page says
                // what to do instead, as the bar shows no cold run.
                if model.asksForRuns {
                    firstRun(first)
                }
            case .done(.coldRunAlone):
                ColdRunDone(model: model)
            case .done(.reviewed):
                RunThroughOutcome(model: model)
            case .counting, .loopingTheSlip, .awaitingOnceMore:
                counting(stage)
            }
            // A step with nothing left to play has nothing to help with,
            // and under a question, help would read as its answers.
            if stage.offersHelp {
                help
            }
        }
        // Set up otherwise once armed (slower, say), the run is no longer
        // the one the teacher's take is for.
        .onChange(of: player.map(model.canRecordTheRun(on:)) ?? false) { _, canRecord in
            if !canRecord { player?.endTheRun() }
        }
    }

    /// The step's first run, asked for alone: the day's cold run, set up
    /// first where it can count, then what to do on losing your place in
    /// it, or a later sitting's warm one.
    @ViewBuilder
    private func firstRun(_ first: CoachStage.FirstRun) -> some View {
        Text(first == .cold ? model.coldRunPrompt : model.firstRunPrompt)
            .fixedSize(horizontal: false, vertical: true)
        // How the song is set up first, before a Space or a pedal plays
        // it, then why.
        if model.coldRunDay != nil {
            if let player {
                ColdRunSetUp(
                    player: player, day: model.coldRunDaySaid,
                    daysNeeded: model.rules.coldRunDaysToPass, held: model.testSetUpHeld,
                    setUp: { model.setUpForTheTest(on: $0, looping: $1) },
                    turnGuitarOff: { model.holdTheGuitarOff(on: $0) })
            }
            recordForTheTeacher
            if let why = model.coldRunWhy {
                Text(why).fixedSize(horizontal: false, vertical: true)
            }
        }
        if let player, let leftOff = model.coldRunLeftOff {
            LeftOffTempo(player: player, bpm: leftOff.bpm, why: leftOff.why) {
                model.forgetPlayed(on: $0)
            }
        }
        if let warning = model.wholeRunLoopWarning {
            ClearTheLoop(warning: warning, player: player)
        }
        // The last of the cold run's own lines, after the set-up and why,
        // before I'm Stuck and Feeling Tense: it pushes nothing of the
        // set-up out of view.
        if first == .cold {
            Text(ColdRunPrompt.lostYourPlace(over: model.stepSong?.part))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Counting clean runs in a row, after how the first run went: on a
    /// review, after how its run through went, looping where it slipped,
    /// then playing it once more, which the count, as the bar's, leaves
    /// off; and while the step's song can't play, neither the count nor
    /// the run once more (``SessionModel/showsCleanInARow``), though a
    /// pass made stays said.
    @ViewBuilder
    private func counting(_ stage: CoachStage) -> some View {
        if case .counting = stage {
            if let firstRun = model.stepFirstRunLine {
                VStack(alignment: .leading, spacing: 10) {
                    FirstRunLine(line: firstRun, coldRun: model.coach.coldRun)
                    ColdRunCountedLine(model: model)
                    KeyBackLine(model: model)
                }
                // The cold run, apart from the count that starts after it,
                // which it isn't one of; a later sitting's first run is the
                // count's first.
                .padding(.bottom, model.coach.coldRun == nil ? 0 : 16)
            }
        } else {
            RunThroughOutcome(model: model)
                .padding(.bottom, 16)
        }
        if let missed = model.coldRunMissedLine {
            Text(missed).fixedSize(horizontal: false, vertical: true)
        }
        if model.showsCleanInARow {
            countSoFar
            if let countHeading = model.countHeading {
                Text(countHeading)
            }
            countDots
        } else if model.coachStage.countsCleanInARow, model.coach.hasPassed {
            // The song can't play: the pass, as played, stays; the runs
            // the rest of the step asks for go.
            passSaid
        } else if model.asksForRuns, let onceMore = model.onceMoreAsked {
            // A review's part held: no more to count, the song once more
            // to play.
            Text(onceMore).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            if let player, let review = model.review {
                SetUpOnceMore(
                    player: player, part: model.runThrough?.played?.part,
                    bpm: model.stepFirstRunBPM, kind: review.kind,
                    turnGuitarOff: { model.holdTheGuitarOff(on: $0) },
                    forgetPlayed: { model.forgetPlayed(on: $0) })
            }
        }
        if model.playsAPlainLoop {
            Button("Save Loop as Section…") { player?.isNamingLoop = true }
                .help("Name the loop as a section, so Progress shows its runs (⌥⌘S)")
        }
    }

    /// What the runs counted so far come to: a pass, where it leaves the
    /// tempo and the rest of the step, clean in a row over a loop or
    /// another section, or whole runs too long for the step.
    @ViewBuilder
    private var countSoFar: some View {
        if model.coach.hasPassed {
            passSaid
            if let restOfStep = model.restOfStep {
                Text(restOfStep).fixedSize(horizontal: false, vertical: true)
            }
            if let player, let wayOut = model.wayOutLoop, let ladder = model.ladder {
                // The part's loop stays on the part until the person
                // widens it: a click on the section around it would play
                // into that loop.
                LoopPart(player: player, wayOut: wayOut, bpm: ladder.passedBPM) {
                    model.forgetPlayed(on: $0)
                }
            }
        } else if let held = model.heldPassageLine {
            // A loop or another section doesn't pass a song step: its runs
            // are worth saying, with what comes next.
            Text(held).fontWeight(.semibold)
        } else if let wholeRuns = model.wholeRunsLine {
            Text(wholeRuns)
        }
    }

    /// The step's pass and where it leaves the tempo.
    @ViewBuilder
    private var passSaid: some View {
        Text("Passed: \(model.coach.target) clean in a row.")
        if let ladder = model.ladder {
            // Wrapped, never cut short: each is a sentence.
            Text(ladder.meaning).fixedSize(horizontal: false, vertical: true)
            Text(ladder.nextTime).fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(Rep.passedMeans)
        }
    }

    /// Clean runs in a row so far, of the number to pass, as dots: a
    /// text VoiceOver reads as the count, so drawn as text is, in the
    /// label color, a run counted filled. The success green measured
    /// 4.1:1 and the secondary gray 3.9:1 in the light appearance, under
    /// a text's 4.5:1, and the audit failed the count (2026-12-30).
    private var countDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<model.coach.target, id: \.self) { dot in
                Image(systemName: dot < model.streak ? "circle.fill" : "circle")
                    .foregroundStyle(Color.primary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(GateCoach.count(clean: model.streak, of: model.coach.target))
        .accessibilityAddTraits(.isStaticText)
    }

    /// The help showing, or the buttons that ask for it.
    @ViewBuilder
    private var help: some View {
        if let help = model.help {
            HelpCard(help: help, dismiss: model.dismissHelp) { suggestion in
                model.take(suggestion)
                // The song's player does what the suggestion says.
                if let action = suggestion.action { player?.apply(action) }
            }
            .id(Self.helpID)
        } else {
            // From memory or played freely, Stuck has nothing to help
            // with: no next try to fix, nor a run.
            HStack {
                if model.coachStage.offersHelp(for: .stuck) {
                    Button("I'm Stuck") { model.askForHelp(.stuck) }
                }
                Button("Feeling Tense") { model.askForHelp(.tense) }
            }
            // Help with a song that can't play would be help with nothing.
            .disabled(model.stepSongBlocksRuns)
        }
    }

    /// Once set up for a cold run that can count, a take of it for the
    /// teacher, armed here and started by Play: from the top, counted in,
    /// as a lesson starts. The take stops as the run is marked, and the
    /// next report lists it under the session.
    @ViewBuilder
    private var recordForTheTeacher: some View {
        // Shown set up otherwise too, unavailable, so it doesn't go
        // without a word as the guitar comes back.
        if let player {
            let canRecord = model.canRecordTheRun(on: player)
            Toggle(
                "Record this run for your teacher",
                isOn: Binding(
                    get: { player.playback.isForTheRun },
                    set: { player.armTheRun($0) })
            )
            .toggleStyle(.checkbox)
            .disabled(player.isRecording || !canRecord)
            .help(
                canRecord
                    ? "Play then counts in two bars and plays the song from the top, recording you"
                    : "Only a run set up to count is recorded for your teacher")
            if player.playback.isRunArmed {
                Text(player.countsInTheRun ? Self.armedLine : Self.armedLineWithoutCountIn)
                    .fixedSize(horizontal: false, vertical: true)
            } else if player.playback.isTheRun {
                Text("Recording this run: it stops when you mark it, and your next report has it.")
                    .fixedSize(horizontal: false, vertical: true)
                if let notWhole = player.runNotTheWholeSongSaid {
                    TintedIconLabel.problem(notWhole)
                }
            }
        }
    }

    /// What the coach says of a scale played freely after its run from
    /// memory, the review's relaxed minute or a recall's phrases: what the
    /// minute is for, that it has no runs to mark (it still counts toward
    /// the day), and on to the next step, or on the last, to finish. The
    /// button's name and its key are kept together, never wrapped apart.
    static func freePlayLine(onLastStep: Bool) -> String {
        let onward =
            onLastStep
            ? "finish with Finish\u{A0}and\u{A0}Save." : "go on with Next\u{A0}Step\u{A0}(⌘→)."
        return "Free play: short phrases of your own, each ending on home, over the drone. "
            + "No runs to mark. When the minute is up, \(onward)"
    }

    /// What Play does once a run for the teacher is armed.
    static let armedLine =
        "Press Play: two bars count in, then the song plays from the top as you're recorded."
    /// What Play does once a run for the teacher is armed, before the
    /// song's beats are found to count in on.
    static let armedLineWithoutCountIn =
        "Press Play: the song plays from the top as you're recorded."
}

private struct HelpCard: View {
    let help: SessionModel.Help
    let dismiss: () -> Void
    let take: (Suggestion) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(help.title).font(.headline)
            ForEach(help.suggestions, id: \.self) { suggestion in
                HStack(alignment: .firstTextBaseline) {
                    Text("• \(suggestion.text)")
                    Spacer()
                    if help.taken.contains(suggestion) {
                        TintedIconLabel.success("Trying It", systemImage: "checkmark")
                    } else {
                        Button("I'll Try This") { take(suggestion) }
                            .accessibilityLabel("Try: \(suggestion.text)")
                    }
                }
            }
            Button("Got It", action: dismiss)
        }
        .padding(10)
        .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(help.title)
    }
}

#Preview("Cold run first") {
    coachPreview(on: .song)
}

#Preview("Cold run first, wide enough for the keys in a row") {
    coachPreview(on: .song, width: 400)
}

#Preview("A song too long at 72 BPM for the step to pass") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92, wholeRunSeconds: 261))
        session.record(.clean)
    }
}

#Preview("Counting a loop that isn't a section") {
    coachPreview(on: .song) { session in
        session.record(.clean)
        session.previewShows(
            HowPlayed(
                tempoBPM: 72, fullSpeedBPM: 92,
                covering: .loop(LoopedPassage(seconds: 12...18, leeway: 2.6))))
        session.record(.clean)
    }
}

#Preview("Two clean in a row") {
    coachPreview(on: .warmUp) { session in
        session.record(.clean)
        session.record(.clean)
    }
}

#Preview("Passed") {
    coachPreview(on: .warmUp) { session in
        for _ in 0..<session.coach.target { session.record(.clean) }
    }
}

#Preview("Passed at 80 of 92 BPM, with next time's tempo") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 80, fullSpeedBPM: 92))
        for _ in 0...session.coach.target { session.record(.clean) }
    }
}

#Preview("Passed at 80 of 92 BPM, then its song gone") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 80, fullSpeedBPM: 92))
        for _ in 0...session.coach.target { session.record(.clean) }
        session.libraryChanged(playable: [])
    }
}

#Preview("Passed at full speed") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92))
        for _ in 0...session.coach.target { session.record(.clean) }
    }
}

#Preview("Passed, then the chorus looped") {
    coachPreview(on: .song) { session in
        for _ in 0...session.coach.target { session.record(.clean) }
        session.previewShows(
            HowPlayed(
                tempoBPM: 92, fullSpeedBPM: 92,
                covering: .section(id: .chorus, name: "Chorus", loop: 30...45)))
    }
}

#Preview("A passed scale, from memory first") {
    coachPreview(on: .scale, drills: [.scale]) { _ in
    } prepared: {
        passFirstScale(in: $0)
    }
}

#Preview("A scale reviewed, then played freely") {
    coachPreview(on: .scale, drills: [.scale]) { session in
        session.stepScales?.choose(.chosen(ScalePath.beginner[0]))
        session.record(.clean)
    } prepared: {
        passFirstScale(in: $0)
    }
}

#Preview("Played freely on the last step, at the coach's width") {
    Text(CoachView.freePlayLine(onLastStep: true))
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: 244, alignment: .leading)
        .padding()
}

/// Passes every part of the path's first scale in `library`, yesterday.
@MainActor
private func passFirstScale(in library: PreviewLibrary) {
    let journal = library.journal
    guard let person = library.person else { return }
    let step = ScalePath.beginner[0]
    let parts = Set(step.gate.map(\.rawValue))
    library.problems.attempt(.notSaved("the preview's passed scale")) {
        for part in parts {
            try journal.pass(
                part, of: step.id, allParts: parts, for: person,
                at: .now.addingTimeInterval(-86_400))
        }
    }
}

#Preview("Stuck, one suggestion tried") {
    coachPreview(on: .warmUp) { session in
        session.askForHelp(.stuck)
        if let first = session.help?.suggestions.first { session.take(first) }
    }
}

#Preview("Stuck on a song with no tempo: slow down by a share of full speed") {
    coachPreview(on: .song, song: PreviewLibrary.noTempoSong) { session in
        session.askForHelp(.stuck)
    }
}

#Preview("Paused") {
    coachPreview(on: .warmUp) { session in
        session.record(.clean)
        session.togglePause()
    }
}

/// The coach on the first `kind` step of a session of `minutes` on `song`
/// with `drills`, the library first `prepared`, after `act`, as wide as
/// the current step's card unless `width` says otherwise; its marks under
/// it, as the steps' panel pins them.
@MainActor
func coachPreview(
    on kind: StepKind, minutes: Int = 15, song: Song = PreviewLibrary.typicalSong,
    drills: [Drill.Slot] = [.warmUp], width: CGFloat = 244,
    _ act: (SessionModel) -> Void = { _ in },
    prepared: (PreviewLibrary) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    prepared(library)
    let flow = SessionFlow.preview(library, minutes: minutes, song: song, drills: drills)
    if let session = flow.session {
        session.go(to: session.kinds.firstIndex(of: kind) ?? 0)
        act(session)
    }
    return Group {
        if let session = flow.session {
            VStack(alignment: .leading, spacing: 10) {
                CoachView(model: session)
                CoachMarkRow(model: session)
            }
        } else {
            Text(flow.problem ?? "The session didn't start.")
        }
    }
    .frame(width: width, alignment: .leading)
    .padding()
}

extension Rep {
    /// What a pass says, under it where no tempo goes with it: a day's
    /// pass could be a good day, so it claims no more than today.
    static let passedMeans = "That wasn't luck."
}

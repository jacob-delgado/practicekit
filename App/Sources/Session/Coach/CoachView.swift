import Coaching
import Library
import Practice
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
                MarkButtons { model.record($0) }
                    .disabled(!model.canRecordRep)
            case .runThrough(let wait):
                // A review's run, and how a missed one went: answers, not
                // reps.
                RunThroughCoach(model: model, wait: wait)
            case .firstRun(let first):
                firstRun(first)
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
        .onChange(of: model.runThroughAnnouncement) { _, said in
            if let said { AccessibilityNotification.Announcement(said).post() }
        }
        // As it happens, not again on coming back to the step.
        .onChange(of: model.coldRunMilestone) { _, milestone in
            guard let milestone else { return }
            AccessibilityNotification.Announcement(
                milestone.said(playing: model.songName ?? "the song")
            ).post()
        }
        .onChange(of: model.keyGivenBack) { _, key in
            guard let key else { return }
            AccessibilityNotification.Announcement(
                KeysBeforeTheTest.backSaid(key, recorded: player?.likelyKey)
            ).post()
        }
        // Set up otherwise once armed (slower, say), the run is no longer
        // the one the teacher's take is for.
        .onChange(of: player.map(model.canRecordTheRun(on:)) ?? false) { _, canRecord in
            if !canRecord { player?.endTheRun() }
        }
    }

    /// The step's first run, asked for alone: the day's cold run, set up
    /// first where it can count, or a later sitting's warm one.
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
                    daysNeeded: model.rules.coldRunDaysToPass, keyBefore: model.keyBeforeTheTest
                ) { model.setUpForTheTest(on: $0, looping: $1) }
            }
            recordForTheTeacher
            if let why = model.coldRunWhy {
                Text(why).fixedSize(horizontal: false, vertical: true)
            }
        }
        if let player, let bpm = model.coldRunLeftOffBPM {
            LeftOffTempo(player: player, bpm: bpm) { model.forgetPlayed(on: $0) }
        }
        // Above the buttons it decides.
        Text(model.practiceStep.cleanMeans).fixedSize(horizontal: false, vertical: true)
        if let warning = model.wholeRunLoopWarning {
            ClearTheLoop(warning: warning, player: player)
        }
        MarkButtons { model.record($0) }
            .disabled(!model.canRecordRep)
        // A cold run can't be played again, so it says how to carry on;
        // under the buttons, which the first cold run's reasons leave
        // little room above.
        if first == .cold {
            Text(ColdRunPrompt.lostYourPlace).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Counting clean runs in a row, after how the first run went: on a
    /// review, after how its run through went, looping where it slipped,
    /// then playing it once more.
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
        if let onceMore = model.onceMoreAsked {
            // A review's part held: no more to count, the song once more
            // to play.
            Text(onceMore).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            if let player, let review = model.review {
                SetUpOnceMore(
                    player: player, part: model.runThrough?.played?.part,
                    bpm: model.stepFirstRunBPM, kind: review.kind
                ) { model.forgetPlayed(on: $0) }
            }
        } else {
            countSoFar
            if let countHeading = model.countHeading {
                Text(countHeading)
            }
            countDots
        }
        if model.playsAPlainLoop {
            Button("Save Loop as Section…") { player?.isNamingLoop = true }
                .help("Name the loop as a section, so Progress shows its runs (⌥⌘S)")
        }
        Text(model.repCleanMeans).fixedSize(horizontal: false, vertical: true)
        MarkButtons { model.record($0) }
            .disabled(!model.canRecordRep)
    }

    /// What the runs counted so far come to: a pass and where it leaves
    /// the tempo, clean in a row over a loop or another section, or whole
    /// runs too long for the step.
    @ViewBuilder
    private var countSoFar: some View {
        if model.coach.hasPassed {
            Text("Passed: \(model.coach.target) clean in a row.")
            if let ladder = model.ladder {
                // Wrapped, never cut short: each is a sentence.
                Text(ladder.meaning).fixedSize(horizontal: false, vertical: true)
                Text(ladder.nextTime).fontWeight(.semibold)
                    .fixedSize(horizontal: false, vertical: true)
                Text(ladder.restOfStep).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(Rep.passedMeans)
            }
        } else if let held = model.heldPassageLine {
            // A loop or another section doesn't pass a song step: its runs
            // are worth saying, with what comes next.
            Text(held).fontWeight(.semibold)
        } else if let wholeRuns = model.wholeRunsLine {
            Text(wholeRuns)
        }
    }

    /// Clean runs in a row so far, of the number to pass, as dots.
    private var countDots: some View {
        HStack(spacing: 6) {
            ForEach(0..<model.coach.target, id: \.self) { dot in
                Image(systemName: dot < model.streak ? "circle.fill" : "circle")
                    .foregroundStyle(dot < model.streak ? .green : .secondary)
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
            HStack {
                Button("I'm Stuck") { model.askForHelp(.stuck) }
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
            }
        }
    }

    /// What Play does once a run for the teacher is armed.
    static let armedLine =
        "Press Play: two bars count in, then the song plays from the top as you're recorded."
    /// What Play does once a run for the teacher is armed, before the
    /// song's beats are found to count in on.
    static let armedLineWithoutCountIn =
        "Press Play: the song plays from the top as you're recorded."
}

/// A step for the cold run alone, once the day's cold run is played: how
/// it went, when it was played here, and on to the next step.
private struct ColdRunDone: View {
    let model: SessionModel

    var body: some View {
        if let coldRun = model.stepFirstRunLine {
            FirstRunLine(line: coldRun, coldRun: model.coach.coldRun)
            ColdRunCountedLine(model: model)
            KeyBackLine(model: model)
            Text("That's today's cold run. Go on with Next Step (⌘→).")
        } else {
            Text("Today's cold run came earlier. Go on with Next Step (⌘→).")
        }
    }
}

/// A clean cold run that counted toward playing the song alone, said
/// under it as it is marked (``CoachView`` says it to VoiceOver as it
/// happens): the count of clean in a row starts after it, at none, and
/// would otherwise be all the screen says of the day the person earned.
private struct ColdRunCountedLine: View {
    let model: SessionModel

    var body: some View {
        if model.coach.coldRun == .clean, let milestone = model.coldRunMilestone {
            let said = milestone.said(playing: model.songName ?? "the song")
            Group {
                switch milestone {
                case .day: Text(said).fixedSize(horizontal: false, vertical: true)
                case .songLearned: TintedIconLabel.success(said, systemImage: "checkmark.seal.fill")
                }
            }
            // The last day as weighty as the first: its seal is hidden from
            // VoiceOver, and the weight carries it above the run's line.
            .fontWeight(.semibold)
        }
    }
}

/// Key given back after the cold run, said, as the song moves under the
/// person's hands (``CoachView`` says it to VoiceOver as it happens).
private struct KeyBackLine: View {
    let model: SessionModel
    @FocusedValue(\.player) private var player

    var body: some View {
        if let key = model.keyGivenBack {
            Text(KeysBeforeTheTest.backSaid(key, recorded: player?.likelyKey))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// How the step's first run went: behind a green check when clean.
private struct FirstRunLine: View {
    let line: String
    /// The day's cold run, when this was it; nil for a later sitting's
    /// first run.
    let coldRun: Rep?

    var body: some View {
        if coldRun == .clean {
            TintedIconLabel.success(line)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(line)
                // A novice rarely plays the cold run clean, and the bar
                // stays where it is; what the miss is for keeps it from
                // reading as a failure.
                if coldRun == .miss {
                    Text("That's normal for a cold run: it shows what to work on today.")
                }
            }
            // Wrapped in the narrow panel beside the steps, never cut short.
            .fixedSize(horizontal: false, vertical: true)
        }
    }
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

#Preview("Cold run due, a loop on") {
    coachPreview(on: .song) { session in
        session.previewShows(
            HowPlayed(
                tempoBPM: 92, fullSpeedBPM: 92,
                covering: .section(id: "chorus", name: "Chorus", loop: 30...45)))
    }
}

#Preview("After a clean cold run at 72 of 92 BPM") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
        session.record(.clean)
    }
}

#Preview("After a missed cold run at full speed, with the guitar off") {
    coachPreview(on: .song) { session in
        session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        session.record(.miss)
    }
}

// The earlier day is recorded as UI tests record it, which only a debug
// build has.
#if DEBUG
    #Preview("Cold run first, the song held at full speed") {
        // Set up as the step sets it, with no engine.
        let player = PlayerModel.preview()
        player.turnGuitarOff()
        return coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        } prepared: { library in
            held(at: 92, in: library)
        }
        .focusedSceneValue(\.player, player)
    }

    #Preview("Cold run first, the guitar kept on") {
        coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92))
        } prepared: { library in
            held(at: 92, in: library)
        }
        // A player with the song's guitar heard, which the button sets.
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Cold run first, set up as it counts, armed for the teacher") {
        // Set up as the step sets it, with no engine.
        let player = PlayerModel.preview(playback: .paused(.armed))
        player.turnGuitarOff()
        return coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent))
        } prepared: { library in
            held(at: 92, in: library)
        }
        .focusedSceneValue(\.player, player)
    }

    #Preview("After a cold run slower than where the song was left off") {
        coachPreview(on: .song) { session in
            session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
            session.record(.clean)
        } prepared: { library in
            held(at: 80, in: library)
        }
    }

    /// `library`'s person holding its typical song at `bpm` yesterday.
    @MainActor
    private func held(at bpm: Int, in library: PreviewLibrary) {
        guard let journal = library.journal, let person = library.person else { return }
        let song = PreviewLibrary.typicalSong.relativePath
        library.problems.attempt(.notSaved("the song's earlier day")) {
            try UITestHistory.practice(
                UITestHistory.Held(path: song, bpm: bpm, after: .nothing),
                by: person, in: journal, before: .now)
        }
    }
#endif

#Preview("First run, the day's cold run played") {
    // An hour plays the song in each of its two stretches.
    coachPreview(on: .song, minutes: 60) { session in
        session.record(.clean)
        if let later = session.kinds.lastIndex(of: .song) { session.go(to: later) }
    }
}

#Preview("A cold run of its own, played") {
    coachPreview(on: .song, drills: [.warmUp, .changes]) { session in
        session.previewShows(HowPlayed(tempoBPM: 72, fullSpeedBPM: 92))
        session.record(.clean)
    }
}

#Preview("A cold run of its own, played in the song's step first") {
    coachPreview(on: .song, drills: [.warmUp, .changes]) { session in
        let coldRun = session.index
        if let reps = session.kinds.lastIndex(of: .song) { session.go(to: reps) }
        session.record(.miss)
        session.go(to: coldRun)
    }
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
                covering: .section(id: "chorus", name: "Chorus", loop: 30...45)))
    }
}

#Preview("A passed scale, from memory first") {
    coachPreview(on: .scale, drills: [.scale]) { _ in
    } prepared: { library in
        guard let journal = library.journal, let person = library.person else { return }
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
}

#Preview("Stuck, one suggestion tried") {
    coachPreview(on: .warmUp) { session in
        session.askForHelp(.stuck)
        if let first = session.help?.suggestions.first { session.take(first) }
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
/// the current step's card unless `width` says otherwise.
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
            CoachView(model: session)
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

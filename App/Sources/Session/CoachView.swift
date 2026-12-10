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
        VStack(alignment: .leading, spacing: 10) {
            if model.awaitsScaleFromMemory {
                // The step above says what Clean is from memory: the
                // shape kept, not a song's every note.
                Text("From memory: one run, judged on its own. It isn't one of the clean in a row.")
                RunButtons { model.record($0) }
                    .disabled(!model.canRecordRep)
            } else if model.coach.awaitsFirstRun {
                Text(
                    model.coach.awaitsColdRun
                        ? model.coldRunPrompt
                        : "First run: play it once, straight through. It counts toward \(model.coach.target) clean in a row."
                )
                if let canCount = model.coldRunCanCount {
                    Text(canCount).fixedSize(horizontal: false, vertical: true)
                    fullSpeedNoGuitar
                    recordForTheTeacher
                }
                leftOffTempo
                // Above the buttons it decides.
                Text(model.practiceStep.cleanMeans)
                if model.coldRunIsOverALoop {
                    TintedIconLabel.problem(
                        "Today's cold run is the whole song: clear the loop first.")
                    Button("Clear Loop") { player?.setLoop(nil) }
                        .help("Clear Loop (\\)")
                }
                RunButtons { model.record($0) }
                    .disabled(!model.canRecordRep)
            } else if model.coach.isDone {
                ColdRunDone(model: model)
            } else {
                if let firstRun = model.stepFirstRunLine {
                    FirstRunLine(line: firstRun, coldRun: model.coach.coldRun)
                        // The cold run, apart from the count that starts
                        // after it, which it isn't one of; a later sitting's
                        // first run is the count's first.
                        .padding(.bottom, model.coach.coldRun == nil ? 0 : 16)
                }
                if let missed = model.coldRunMissedLine {
                    Text(missed).fixedSize(horizontal: false, vertical: true)
                }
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
                    // A loop or another section doesn't pass a song step:
                    // its runs are worth saying, with what comes next.
                    Text(held).fontWeight(.semibold)
                } else if let wholeRuns = model.wholeRunsLine {
                    Text(wholeRuns)
                }
                if let countHeading {
                    Text(countHeading)
                }
                HStack(spacing: 6) {
                    ForEach(0..<model.coach.target, id: \.self) { dot in
                        Image(systemName: dot < model.streak ? "circle.fill" : "circle")
                            .foregroundStyle(dot < model.streak ? .green : .secondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(GateCoach.count(clean: model.streak, of: model.coach.target))
                .accessibilityAddTraits(.isStaticText)
                if model.playsAPlainLoop {
                    Button("Save Loop as Section…") { player?.isNamingLoop = true }
                        .help("Name the loop as a section, so Progress shows its runs (⌥⌘S)")
                }
                Text(model.practiceStep.cleanMeans)
                RunButtons { model.record($0) }
                    .disabled(!model.canRecordRep)
            }
            // A step with nothing left to play has nothing to help with.
            if !model.coach.isDone {
                help
            }
        }
        // Set up otherwise once armed (slower, say), the run is no longer
        // the one the teacher's take is for.
        .onChange(of: player.map(model.canRecordTheRun(on:)) ?? false) { _, canRecord in
            if !canRecord { player?.endTheRun() }
        }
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
            .disabled(model.stepSongCantPlay)
        }
    }

    /// Sets the song up for a cold run that can count: full speed, in the
    /// band's key, and the song's guitar off for the person to play; gone
    /// once it is, however it was set. What was played before it is
    /// forgotten: a few bars heard slower, with the guitar, are none of the
    /// cold run.
    @ViewBuilder
    private var fullSpeedNoGuitar: some View {
        if let player, player.speed != 1 || !player.guitarIsSilent || player.keyShift != .none {
            Button("Set Full Speed, Guitar Off") {
                player.speed = 1
                player.keyShift = .none
                player.turnGuitarOff()
                player.forgetPlayed()
            }
            .help(
                "Play at full speed, in the song's own key, with the song's guitar off (No guitar in the mixer, which turns off keys and pads too)"
            )
        } else if player != nil {
            // Said, not only in the help: the person hears less of the song.
            Text(Self.guitarOff)
        }
    }

    /// What is off once set up: the "other" stem holds keys and pads too.
    static let guitarOff = "The song's guitar is off, and keys and pads with it."

    /// Once set up for a cold run that can count, a take of it for the
    /// teacher, armed here and started by Play: from the top, counted in,
    /// as a lesson starts. The take stops as the run is marked, and the
    /// next report lists it under the session.
    @ViewBuilder
    private var recordForTheTeacher: some View {
        if let player, model.canRecordTheRun(on: player) {
            Toggle(
                "Record this run for your teacher",
                isOn: Binding(
                    get: { player.recording.isForTheRun },
                    set: { player.armTheRun($0) })
            )
            .toggleStyle(.checkbox)
            .disabled(player.isRecording)
            .help("Play then counts in two bars and plays the song from the top, recording you")
            if player.recording == .armed {
                Text(player.countsInTheRun ? Self.armedLine : Self.armedLineWithoutCountIn)
                    .fixedSize(horizontal: false, vertical: true)
            } else if player.recording.isTheRun {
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

    /// Sets the song to the tempo the cold run asks for, where it was left
    /// off; gone once it plays at it, however it was set. What was played
    /// before is forgotten, as a few bars heard at another tempo are none
    /// of the cold run.
    @ViewBuilder
    private var leftOffTempo: some View {
        if let player, let bpm = model.coldRunLeftOffBPM, player.playingTempoBPM != bpm {
            Button("Set \(bpm) BPM") {
                player.play(atBPM: bpm)
                player.forgetPlayed()
            }
            .help("Play the song at \(bpm) BPM, where you left off")
        }
    }

    /// What the dots count: "Clean in a row", saying what for while it
    /// isn't the step's own ("Clean in a row: Chorus alone"), and that it
    /// comes next right after the cold run ("Next: 5 clean in a row"), as
    /// five empty dots under a clean cold run read as if it didn't count.
    /// Once passed, said only then, under the line saying so.
    private var countHeading: String? {
        if let countsFor = model.countsFor { return "Clean in a row: \(countsFor)" }
        if model.coach.hasPassed { return nil }
        let countStarts = model.coach.coldRun != nil && model.coach.reps.isEmpty
        return countStarts ? "Next: \(model.coach.target) clean in a row" : "Clean in a row"
    }
}

/// A step for the cold run alone, once the day's cold run is played: how
/// it went, when it was played here, and on to the next step.
private struct ColdRunDone: View {
    let model: SessionModel

    var body: some View {
        if let coldRun = model.stepFirstRunLine {
            FirstRunLine(line: coldRun, coldRun: model.coach.coldRun)
            Text("That's today's cold run. Go on with Next Step (⌘→).")
        } else {
            Text("Today's cold run came earlier. Go on with Next Step (⌘→).")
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

/// Clean and Miss, the cold run's too, each with its key beside it, since
/// a hand on the guitar reaches for a key, not the pointer: in a row, or
/// one under the other where a row doesn't fit.
private struct RunButtons: View {
    let record: (Rep) -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { buttons }
            VStack(alignment: .leading) { buttons }
        }
    }

    @ViewBuilder
    private var buttons: some View {
        HStack(spacing: 4) {
            Button("Clean") { record(.clean) }
                .help("Clean (Return)")
                .accessibilityHint("Or press Return.")
            KeyCap(symbol: "↩", key: "Return")
        }
        HStack(spacing: 4) {
            Button("Miss") { record(.miss) }
                .help("Miss (Delete)")
                .accessibilityHint("Or press Delete.")
            KeyCap(symbol: "⌫", key: "Delete")
        }
    }
}

/// A key as the keyboard marks it ("↩ Return"), on a faint fill: an
/// outline would read as a small button. VoiceOver skips it, as the
/// button's hint says the key.
private struct KeyCap: View {
    let symbol: String
    let key: String

    var body: some View {
        Text("\(symbol) \(key)")
            .font(.caption)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.quaternary, in: .rect(cornerRadius: 4))
            .accessibilityHidden(true)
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
        session.songPlaying = HowPlayed(
            tempoBPM: 92, fullSpeedBPM: 92,
            covering: .section(id: "chorus", name: "Chorus", loop: 30...45))
    }
}

#Preview("After a clean cold run at 72 of 92 BPM") {
    coachPreview(on: .song) { session in
        session.songPlaying = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92)
        session.record(.clean)
    }
}

#Preview("After a missed cold run at full speed, with the guitar off") {
    coachPreview(on: .song) { session in
        session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent)
        session.record(.miss)
    }
}

// The earlier day is recorded as UI tests record it, which only a debug
// build has.
#if DEBUG
    #Preview("Cold run first, the song held at full speed") {
        coachPreview(on: .song) { session in
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
        } prepared: { library in
            held(at: 92, in: library)
        }
        // A player with the song's guitar heard, which the button sets.
        .focusedSceneValue(\.player, PlayerModel.preview())
    }

    #Preview("Cold run first, set up as it counts, armed for the teacher") {
        // Set up as Set Full Speed, Guitar Off sets it, with no engine.
        let player = PlayerModel.preview()
        player.mix[.other].isMuted = true
        player.recording = .armed
        return coachPreview(on: .song) { session in
            session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92, guitar: .silent)
        } prepared: { library in
            held(at: 92, in: library)
        }
        .focusedSceneValue(\.player, player)
    }

    #Preview("After a cold run slower than where the song was left off") {
        coachPreview(on: .song) { session in
            session.songPlaying = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92)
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
        session.songPlaying = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92)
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
        session.songPlaying = HowPlayed(tempoBPM: 72, fullSpeedBPM: 92, wholeRunSeconds: 261)
        session.record(.clean)
    }
}

#Preview("Counting a loop that isn't a section") {
    coachPreview(on: .song) { session in
        session.record(.clean)
        session.songPlaying = HowPlayed(
            tempoBPM: 72, fullSpeedBPM: 92,
            covering: .loop(LoopedPassage(seconds: 12...18, leeway: 2.6)))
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
        session.songPlaying = HowPlayed(tempoBPM: 80, fullSpeedBPM: 92)
        for _ in 0...session.coach.target { session.record(.clean) }
    }
}

#Preview("Passed at full speed") {
    coachPreview(on: .song) { session in
        session.songPlaying = HowPlayed(tempoBPM: 92, fullSpeedBPM: 92)
        for _ in 0...session.coach.target { session.record(.clean) }
    }
}

#Preview("Passed, then the chorus looped") {
    coachPreview(on: .song) { session in
        for _ in 0...session.coach.target { session.record(.clean) }
        session.songPlaying = HowPlayed(
            tempoBPM: 92, fullSpeedBPM: 92,
            covering: .section(id: "chorus", name: "Chorus", loop: 30...45))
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

/// The coach on the first `kind` step of a session of `minutes` on a song
/// with `drills`, the library first `prepared`, after `act`, as wide as
/// the current step's card unless `width` says otherwise.
@MainActor
private func coachPreview(
    on kind: StepKind, minutes: Int = 15, drills: [Drill.Slot] = [.warmUp],
    width: CGFloat = 244, _ act: (SessionModel) -> Void = { _ in },
    prepared: (PreviewLibrary) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    prepared(library)
    let flow = SessionFlow.preview(
        library, minutes: minutes, song: PreviewLibrary.typicalSong, drills: drills)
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

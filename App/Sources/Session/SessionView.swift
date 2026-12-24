import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI

/// A guided session: the steps beside the main view, the current one open
/// with its coach, and the session's controls (docs/design.md, *Session*).
struct SessionView: View {
    @Bindable var model: SessionModel
    /// Where a save beside a song that fails is said.
    let problems: LibraryProblems
    /// Who practices: a step's song records and lists their takes.
    let practicing: LibraryProblems.Owner?
    /// The people now, by ID, whose takes a step's song says show only to
    /// them.
    let people: @MainActor () -> Set<UUID>
    /// The library's songs, for the steps that play one.
    let songs: [Song]
    /// The songs in the Trash, which Put Back brings back.
    let trashed: [TrashedSong]
    /// Opens the files to import, for a song step whose song can't play,
    /// asking for the one the song named came from.
    let importAgain: (_ songName: String) -> Void
    /// Puts a song step's song back from the Trash.
    let putBack: (TrashedSong) -> Void
    @Environment(TunerModel.self) private var tuner: TunerModel?

    var body: some View {
        HStack(spacing: 0) {
            if model.isFocused {
                StepList(model: model)
                    .frame(width: 200)
            } else {
                StepsPanel(model: model)
                    .frame(width: 300)
            }
            Divider()
            // The step's screen stays where it is as Focus changes the
            // steps' look, so its player isn't made again, nor its song
            // loaded again.
            VStack(spacing: 0) {
                if model.isFocused {
                    FocusedStep(model: model)
                    Divider()
                }
                main
            }
            // The player's floor beside the steps, the mixer beside it
            // (PlayerView.minimumWidth); one fixed width, whatever the step
            // shows, so the window's split view never follows its content.
            .frame(minWidth: PlayerView.minimumWidth, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("Session")
        .toolbar { controls }
    }

    /// The step's own screen. One that can't show what it needs says why
    /// in a sentence, with Next and Stop in the bar; never filler.
    @ViewBuilder
    private var main: some View {
        switch model.practiceStep {
        case .tune:
            if let tuner {
                TunerView(model: tuner, ownTuner: model.next)
            } else {
                unavailable("The tuner isn't available right now.")
            }
        case .hearIt(let focus), .coldRun(let focus), .song(let focus), .eyesClosed(let focus):
            songStep(focus)
        case .putBackTogether(let song):
            songStep(.whole(song))
        case .partMissedMost(let focus):
            // Unlooped: the coach's Loop button loops the part found from
            // a bar before it, and whatever is chosen in the step after.
            songStep(.whole(focus.song))
                .sheet(isPresented: $model.isChoosingPart) {
                    ChoosePartSheet(
                        parts: model.partsToChoose, misses: model.missesInParts,
                        current: model.partWorkedOn, chose: model.choosePart,
                        cancel: { model.isChoosingPart = false })
                }
        case .drill(.warmUp):
            WarmUpView(exercise: WarmUp.exercise(on: model.record.startedAt))
        case .drill(.scale), .scaleFromMemory:
            if let scales = model.stepScales {
                // Paused, the step holds: its review's minute can't start,
                // nor a scale be marked known; ended, under its summary, too.
                ScaleView(model: scales, choose: model.chooseScale)
                    .disabled(model.isPaused || model.isEnded)
                    // A recall's step is another scale step's, not this one.
                    .id(ObjectIdentifier(scales))
                    .task(
                        id: SongScaleSource(
                            song: model.songID, passed: Set(scales.passedOn.keys))
                    ) {
                        scales.readSongScale(of: model.songID.flatMap { song(.whole($0)) })
                    }
            } else {
                unavailable("Your scale progress couldn't be read.")
            }
        case .drill(.changes(let choice)):
            changesStep(choice)
        case .review:
            if let review = model.review {
                songStep(.whole(review.song))
            } else {
                instructions("Play something you learned before, start to finish.")
            }
        case .rest:
            instructions(
                "Put the guitar down. Stretch your hands and shoulders, and stay off your phone.")
        }
    }

    /// The chord changes `choice` drills, with Choose Changes… to drill
    /// others; paused, the step holds, its minute unable to start or be
    /// saved.
    private func changesStep(_ choice: Drill.ChangeChoice) -> some View {
        Group {
            switch choice {
            case .fromSong:
                // The session's song, whether or not the plan kept a step of it.
                if let songID = model.songID, let song = song(.whole(songID)),
                    let chords = model.chords(for: .song(song))
                {
                    ChordChangesView(model: chords) { model.isChoosingChanges = true }
                        .disabled(model.isPaused)
                } else {
                    unavailable("The song for these chord changes isn't in the library.")
                }
            case .pair(let change):
                if let chords = model.chords(for: .pair(change)) {
                    ChordChangesView(model: chords) { model.isChoosingChanges = true }
                        .disabled(model.isPaused)
                } else {
                    unavailable(
                        "These chord changes can't be recorded without someone practicing.")
                }
            }
        }
        // On the step, not its button, so the Session menu opens it
        // whatever the step shows.
        .sheet(isPresented: $model.isChoosingChanges) {
            TwoChordsChooser(
                initial: Self.pair(of: choice), hasSong: model.songID != nil, done: choseChanges)
        }
    }

    /// Choose Changes closed: on the changes chosen, if any.
    private func choseChanges(_ drill: Drill?) {
        if case .changes(let chosen)? = drill { model.chooseChanges(chosen) }
        model.isChoosingChanges = false
    }

    /// The two chords `choice` drills, if it is two chosen.
    private static func pair(of choice: Drill.ChangeChoice) -> ChordChange? {
        guard case .pair(let change) = choice else { return nil }
        return change
    }

    /// The player for `focus`, or why it can't play.
    @ViewBuilder
    private func songStep(_ focus: SongFocus) -> some View {
        if let song = song(focus), let stems = song.stems {
            PlayerView(
                song: song, stems: stems, journal: model.journal, problems: problems,
                practicing: practicing,
                people: people, recordsPlaying: false, part: focus.part,
                mixerShown: $model.showsMixer, importAgain: importAgain,
                loaded: { model.playerLoaded(focus.song, phase: $0) },
                closing: { model.sessionScreenPlayerClosing($0) }
            )
            .id(song.id)
        } else if let click = model.stepClickInstead {
            toTheClick(focus, startingAt: click.bpm)
                // As the player tells the coach of a song it shows.
                .task(id: focus) { model.showClickInstead() }
        } else if let inTrash = inTrash(focus) {
            unavailable(
                "\(inTrash.title) is in the Trash. Put it back to practice it, or skip this step.",
                puttingBack: inTrash)
        } else {
            let listed = songs.first { $0.id == focus.song }
            // Only a step that counts runs: Hear It is for listening.
            let clickAt =
                model.step.countsReps
                ? listed?.tempo.fullSpeedBPM.map {
                    (bpm: model.clickInsteadTempo(fullSpeedBPM: $0), fullSpeed: $0)
                } : nil
            unavailable(
                missing(focus, orWithClick: clickAt != nil), importing: listed?.name,
                clickAt: clickAt)
        }
    }

    /// What to do with the song's tracks gone and the click in their
    /// place, and Import Again… to have them back.
    private func toTheClick(_ focus: SongFocus, startingAt bpm: Int) -> some View {
        VStack(spacing: 12) {
            Text(model.stepTitle).pageTitleStyle()
            Image(systemName: "metronome")
                .font(.title)
                .accessibilityHidden(true)
            Text(
                "Play \(what(focus)) to the click, starting at \(bpm) BPM. Change the tempo in "
                    + "the bar below if you need to, and mark each run as you would with the "
                    + "song. Runs to the click alone count for today, not toward playing the "
                    + "song with its tracks."
            )
            .multilineTextAlignment(.center)
            .frame(maxWidth: 420)
            if let listed = songs.first(where: { $0.id == focus.song }) {
                Button("Import Again…") { importAgain(listed.name) }
            }
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.stepTitle)
    }

    /// What of its song `focus` works on: "Harbor Road", "the Chorus of
    /// Harbor Road".
    private func what(_ focus: SongFocus) -> String {
        let name =
            songs.first { $0.id == focus.song }?.name ?? Song.untitled
        return focus.part.map { "the \($0.name) of \(name)" } ?? name
    }

    /// The step's title and what to do, where its screen is the person's.
    private func instructions(_ sentence: String) -> some View {
        VStack(spacing: 12) {
            Text(model.stepTitle).pageTitleStyle()
            Text(sentence)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.stepTitle)
    }

    /// Why the step can't show what it needs, and the ways on: putting
    /// back the song `puttingBack` names from the Trash, importing the
    /// song `importing` names again, playing it with the click from a
    /// tempo when `clickAt` says one, else skipping or finishing.
    private func unavailable(
        _ sentence: String, puttingBack: TrashedSong? = nil, importing: String? = nil,
        clickAt: (bpm: Int, fullSpeed: Int)? = nil
    ) -> some View {
        VStack(spacing: 12) {
            Text(model.stepTitle).pageTitleStyle()
            Image(systemName: "exclamationmark.triangle")
                .font(.title)
                .accessibilityHidden(true)
            Text(sentence)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            HStack {
                if let puttingBack {
                    Button("Put Back") { putBack(puttingBack) }
                }
                if let importing {
                    Button("Import Again…") { importAgain(importing) }
                }
                if let clickAt {
                    Button("Play It with the Click") {
                        model.playWithClick(at: clickAt.bpm, fullSpeedBPM: clickAt.fullSpeed)
                    }
                }
                if model.isOnLastStep {
                    Button("Finish and Save", action: model.finish)
                } else {
                    Button("Skip This Step", action: model.next)
                }
            }
        }
        .padding()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(model.stepTitle)
    }

    /// The playable song `focus` works on, if it's still in the library.
    private func song(_ focus: SongFocus) -> Song? {
        songs.first { $0.id == focus.song && $0.isPlayable }
    }

    /// The song `focus` works on, if it's in the Trash.
    private func inTrash(_ focus: SongFocus) -> TrashedSong? {
        guard !songs.contains(where: { $0.id == focus.song }) else { return nil }
        return trashed.first { $0.id == focus.song }
    }

    /// Why `focus`'s song can't play, and the ways on: importing it again,
    /// playing it with the click when `orWithClick`, or skipping.
    private func missing(_ focus: SongFocus, orWithClick: Bool) -> String {
        guard let song = songs.first(where: { $0.id == focus.song }) else {
            return "The song isn't in the library anymore."
        }
        let ways =
            orWithClick
            ? "Import it again, play it with the click instead, or skip this step."
            : "Import it again, or skip this step."
        return "\(song.name) can't play: its separated tracks are missing. " + ways
    }

    @ToolbarContentBuilder
    private var controls: some ToolbarContent {
        // Previous, Pause, Next and Finish are in the bar along the bottom
        // of the window; Focus changes this view, so it stays here. A
        // toggle, so it looks on while on, and VoiceOver says which.
        ToolbarItem {
            @Bindable var model = model
            Toggle("Focus", systemImage: "scope", isOn: $model.isFocused)
                .toggleStyle(.button)
                .help(model.isFocused ? "Leave Focus (⌘⇧F)" : "Focus (⌘⇧F)")
        }
    }
}

/// The steps, with the session's time; the current step open with its coach.
struct StepsPanel: View {
    /// The open step's identity, to keep its foot in view.
    static let currentStepID = "CurrentStep"
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Session").font(.headline)
                Spacer()
                Text(Self.clock(model.elapsed)).monospacedDigit()
                    .accessibilityLabel("Session time \(Self.spoken(model.elapsed))")
            }
            ScrollViewReader { proxy in
                ScrollView {
                    steps
                }
                // Help opens at the foot of the step, which a small screen
                // leaves out of view: brought in whole, its Got It with it.
                .onChange(of: model.help != nil) { _, isShown in
                    if isShown { proxy.scrollTo(CoachView.helpID, anchor: .bottom) }
                }
                // What the coach asks next (a review's Loop the Chorus, its
                // run once more) comes in at the foot of the step, over the
                // marks pinned under it: brought into view as it does.
                .onChange(of: model.coachStage) {
                    proxy.scrollTo(Self.currentStepID, anchor: .bottom)
                }
            }
            if model.step.countsReps {
                // An edge for the steps to scroll under: without it, a line
                // cut at the scroll's foot read as the coach's text cut
                // short. Not a safeAreaBar: over the scroll, its buttons
                // weren't where accessibility looked for them (XCUI found
                // Clean not hittable).
                Divider()
                CoachMarkRow(model: model)
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Steps")
    }

    /// Each step, the current one open.
    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(model.steps.indices, id: \.self) { index in
                if index == model.index {
                    CurrentStep(model: model).id(Self.currentStepID)
                } else {
                    Button {
                        model.go(to: index)
                    } label: {
                        HStack {
                            Image(
                                systemName: index < model.index
                                    ? "checkmark.circle" : "circle"
                            )
                            .accessibilityHidden(true)
                            Text(model.title(ofStepAt: index))
                            Spacer()
                            Text("\(model.record.orderedSteps[index].plannedMinutes) min")
                                .monospacedDigit()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }
            }
        }
    }

    static func clock(_ seconds: Double) -> String {
        Duration.seconds(Int(max(0, seconds.rounded()))).formatted(.time(pattern: .minuteSecond))
    }

    static func spoken(_ seconds: Double) -> String {
        Duration.seconds(max(0, seconds.rounded())).formatted(
            .units(allowed: [.minutes, .seconds], width: .wide))
    }
}

/// A step's time left. Past its plan it keeps counting, below zero and in
/// red ("−0:05"); the minus sign and VoiceOver's "over" say so without
/// relying on the color. A step the coach asks to finish past its time
/// (`mayRunOver`) isn't red: running over is what it asks.
struct StepCountdown: View {
    let remaining: Double
    var mayRunOver = false

    var body: some View {
        let isOver = remaining < 0
        Text(text)
            .monospacedDigit()
            .foregroundStyle(
                isOver && !mayRunOver ? AnyShapeStyle(.red) : AnyShapeStyle(.primary)
            )
            .accessibilityLabel(
                isOver
                    ? "\(StepsPanel.spoken(-remaining)) over"
                    : "\(StepsPanel.spoken(remaining)) left")
    }

    /// The time left as shown: "4:59", or past the plan "−0:05".
    var text: String {
        (remaining < 0 ? "−" : "") + StepsPanel.clock(abs(remaining))
    }
}

/// The open step: its countdown, instructions and coach.
private struct CurrentStep: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.stepTitle).font(.title3.bold())
                Spacer()
                StepCountdown(remaining: model.stepRemaining, mayRunOver: model.stepMayRunOver)
            }
            if let detail = model.details[model.index] {
                Text(detail)
            }
            PausedBanner(model: model)
            if model.step.countsReps {
                CoachView(model: model)
            } else if model.step == .rest {
                Text("Off the guitar. Your flash cards are ready.")
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }
}

/// Focus: the step names at the side, each a button to jump to it.
private struct StepList: View {
    let model: SessionModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(StepsPanel.clock(model.elapsed)).font(.title2.monospacedDigit())
                .accessibilityLabel("Session time \(StepsPanel.spoken(model.elapsed))")
            ForEach(model.steps.indices, id: \.self) { index in
                Button {
                    model.go(to: index)
                } label: {
                    Label(
                        model.title(ofStepAt: index),
                        systemImage: index == model.index
                            ? "arrowtriangle.right.fill"
                            : index < model.index ? "checkmark.circle" : "circle"
                    )
                    .fontWeight(index == model.index ? .bold : .regular)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Steps")
    }
}

/// Focus: the current step large, its countdown readable from across the room.
private struct FocusedStep: View {
    let model: SessionModel

    var body: some View {
        VStack(spacing: 12) {
            Text(model.stepTitle).pageTitleStyle()
            StepCountdown(remaining: model.stepRemaining, mayRunOver: model.stepMayRunOver)
                .font(.system(size: 64, weight: .light))
            PausedBanner(model: model)
            if model.step.countsReps {
                Group {
                    CoachView(model: model)
                    CoachMarkRow(model: model)
                }
                .font(.title3)
                .controlSize(.large)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

/// While the session is paused: why, and Resume. Clean and Miss wait for it.
private struct PausedBanner: View {
    let model: SessionModel

    var body: some View {
        if let pause = model.pause {
            HStack {
                Label(
                    pause == .macSlept ? "Paused while your Mac was asleep" : "Paused",
                    systemImage: "pause.circle")
                Spacer()
                Button("Resume") { model.togglePause() }
            }
            .padding(8)
            .background(.yellow.opacity(0.15), in: .rect(cornerRadius: 8))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Paused")
        }
    }
}

#Preview("Warm-up, two clean in a row") {
    sessionPreview(on: .warmUp) { session in
        session.record(.clean)
        session.record(.clean)
    }
}

#Preview("Warm-up, dark") {
    sessionPreview(on: .warmUp) { $0.record(.clean) }
        .preferredColorScheme(.dark)
}

#Preview("Scale") {
    sessionPreview(on: .scale, drills: [.warmUp, .scale])
}

#Preview("The song's cold run, before its own changes") {
    sessionPreview(on: .song, drills: [.warmUp, .changes]) { $0.record(.clean) }
}

#Preview("Review") {
    sessionPreview(on: .review)
}

#Preview("Paused") {
    sessionPreview(on: .warmUp) { $0.togglePause() }
}

#Preview("Focus") {
    sessionPreview(on: .warmUp) { session in
        session.record(.clean)
        session.isFocused = true
    }
}

#Preview("Song no longer in the library") {
    sessionPreview(on: .song, songs: [])
}

#Preview("Song in the Trash") {
    let typical = PreviewLibrary.typicalSong
    let inTrash = TrashedSong(
        id: typical.id, title: typical.name, since: .now,
        folder: URL(filePath: "/Trash/\(typical.id.uuid)"))
    return sessionPreview(on: .song, songs: [], trashed: [inTrash])
}

#Preview("Song's stems gone") {
    sessionPreview(on: .song, song: PreviewLibrary.stemsDeletedSong)
}

#Preview("Song's stems gone, its tempo known") {
    let song = stemsDeletedSong(tempoBPM: 100)
    return sessionPreview(on: .song, song: song, songs: [song])
}

#Preview("Song's stems gone, played with the click") {
    let song = stemsDeletedSong(tempoBPM: 100)
    return sessionPreview(on: .song, song: song, songs: [song]) {
        $0.playWithClick(at: 100, fullSpeedBPM: 100)
    }
}

/// The song whose stems were deleted with its tempo, as one imported
/// once keeps it in the library.
@MainActor
private func stemsDeletedSong(tempoBPM: Double) -> Song {
    let deleted = PreviewLibrary.stemsDeletedSong
    return deleted.setting(\.tempo, to: SongTempo(foundBPM: tempoBPM))
}

#Preview("A step over its time") {
    StepCountdown(remaining: -35)
        .font(.system(size: 64, weight: .light))
        .padding()
}

#Preview("A step over its time, as its coach asks") {
    StepCountdown(remaining: -35, mayRunOver: true)
        .font(.system(size: 64, weight: .light))
        .padding()
}

/// A 15-minute session for `library`'s person on `song` with `drills`,
/// shown on its first `kind` step after `act`, in a window's main area.
/// `songs` is the library the session looks its song up in, and
/// `trashed` the songs in the Trash.
@MainActor
private func sessionPreview(
    on kind: StepKind, song: Song? = nil, drills: [Drill.Slot] = [.warmUp],
    songs: [Song]? = nil, trashed: [TrashedSong] = [], _ act: (SessionModel) -> Void = { _ in }
) -> some View {
    let library = PreviewLibrary.practiced()
    let flow = SessionFlow.preview(
        library, song: song ?? PreviewLibrary.typicalSong, drills: drills)
    if let session = flow.session {
        session.go(to: session.kinds.firstIndex(of: kind) ?? 0)
        act(session)
    }
    return Group {
        if let session = flow.session {
            SessionView(
                model: session, problems: library.problems,
                practicing: PreviewLibrary.practicing, people: { [] },
                songs: songs ?? PreviewLibrary.songs, trashed: trashed, importAgain: { _ in },
                putBack: { _ in })
        } else {
            Text(flow.problem ?? "The session didn't start.")
        }
    }
    .environment(ScaleListener(offline: true))
    .environment(MetronomeModel(offline: true))
    .frame(width: 1000, height: 680)
}

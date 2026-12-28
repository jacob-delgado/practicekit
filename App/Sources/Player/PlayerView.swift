import AudioEngine
import Journal
import Library
import Practice
import PracticeVocabulary
import SongTempo
import SwiftUI
import Theory
import Tuner

/// The player for one song: its waveform, speed and key, with transport in
/// the toolbar and the mixer in the Inspector.
struct PlayerView: View {
    @State private var model: PlayerModel
    /// Whether the mixer shows, where no owner keeps it.
    @State private var showsOwnMixer = false
    @State private var renaming: SongSection?

    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @Environment(\.undoManager) private var undoManager
    @Environment(TempoCorrector.self) private var corrector: TempoCorrector?
    /// The window's part in a switch of who's practicing, which pauses
    /// the song and saves what was played as someone else is chosen.
    @Environment(WindowModels.self) private var windowModels: WindowModels?
    /// The click every window's bar shows, whose song this is while it is
    /// open.
    @Environment(MetronomeModel.self) private var metronome: MetronomeModel?
    /// Whether the window is in front, the one the menus act on.
    @Environment(\.appearsActive) private var appearsActive
    private let recordsPlaying: Bool
    private let practice: (() -> Void)?
    /// Whether the mixer shows, kept by an owner that lays the player out
    /// beside more of its own; nil where the player keeps it.
    private let ownersMixer: Binding<Bool>?

    /// The player for `song`, from its separated tracks, `stems`, set up as
    /// `person`, the person practicing, keeps it, its takes those of
    /// `practicing`, the same person, among `people`, the people now.
    /// Outside a session,
    /// playing it is recorded as just playing and `practice` (when given)
    /// plans a session with it; in a session it is practice, recorded by
    /// the session, and a step on one part, `part`, loops it once the song
    /// is ready, as every part's loop is set (``PlayerModel/loop(_:)``).
    /// Its mixer shows as `mixerShown` says, where its owner lays it out
    /// beside more (a session, whose window puts its sidebar away for
    /// it), else as it keeps it itself.
    init(
        song: Song, stems: StemFiles, journal: Journal, problems: LibraryProblems,
        person: Person?, practicing: LibraryProblems.Owner?,
        people: @escaping @MainActor () -> Set<UUID>, recordsPlaying: Bool = true,
        guitarOff: Bool = false, part: SongFocus.Part? = nil,
        mixerShown: Binding<Bool>? = nil,
        importAgain: ((_ songName: String) -> Void)? = nil,
        loaded: ((PlayerModel.Phase) -> Void)? = nil,
        closing: ((PlayerModel) -> Void)? = nil,
        learn: ((ModalScale) -> Void)? = nil, practice: (() -> Void)? = nil
    ) {
        self.init(
            model: PlayerModel(
                song: song, stems: stems, journal: journal, problems: problems,
                person: person, practicing: practicing, people: people),
            recordsPlaying: recordsPlaying,
            guitarOff: guitarOff, part: part, mixerShown: mixerShown, importAgain: importAgain,
            loaded: loaded, closing: closing, learn: learn, practice: practice)
        librarySong = song
    }

    /// The player for `model`'s song, as above. A model already loaded (a
    /// preview's sample) is shown as it is.
    init(
        model: PlayerModel, recordsPlaying: Bool = true, guitarOff: Bool = false,
        part: SongFocus.Part? = nil, mixerShown: Binding<Bool>? = nil,
        importAgain: ((_ songName: String) -> Void)? = nil,
        loaded: ((PlayerModel.Phase) -> Void)? = nil,
        closing: ((PlayerModel) -> Void)? = nil,
        learn: ((ModalScale) -> Void)? = nil, practice: (() -> Void)? = nil
    ) {
        _model = State(initialValue: model)
        ownersMixer = mixerShown
        self.loaded = loaded
        self.closing = closing
        self.recordsPlaying = recordsPlaying
        self.guitarOff = guitarOff
        loopedPart = part
        self.importAgain = importAgain
        self.learn = learn
        self.practice = practice
    }

    /// Opens the files to import, asking for the one the song came from,
    /// for a song whose tracks can't be read.
    private let importAgain: ((_ songName: String) -> Void)?

    /// Told each time the song loads or fails to: a session takes no runs
    /// of a song that can't play.
    private let loaded: ((PlayerModel.Phase) -> Void)?
    /// Told as the player closes, with what it shows then: a session
    /// takes a run marked on another screen as played so.
    private let closing: ((PlayerModel) -> Void)?
    /// Opens Theory and Cards on the song's key (Learn This Key).
    private let learn: ((ModalScale) -> Void)?

    /// Opened from Play to play along: the guitar part off once it loads.
    private let guitarOff: Bool
    /// The part to loop once the song loads, as its step loops it: the
    /// session step's part.
    private let loopedPart: SongFocus.Part?
    /// The song as the library last read it, which the player takes when it
    /// changes: its tempo corrected in another window, say.
    private var librarySong: Song?

    var body: some View {
        content
            // No minimum size of its own: what fits inside (the status
            // control's variants, wrapping text) must never change the size
            // the split view gives the player, or the two resize each other
            // until AppKit stops the app (seen on CI's 1024-point screen).
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            .navigationTitle(model.song.name)
            .toolbar { toolbar }
            .modifier(SetlistPlayback(model: model))
            .modifier(TuningSheetPresenter(model: model))
            // The window's undo manager, not the sheet's: Undo Change Song
            // Tempo is in the Edit menu once the sheet has closed.
            .sheet(isPresented: $model.isShowingTempo) {
                TempoSheet(model: model, undoManager: undoManager)
            }
            .inspector(isPresented: mixerShown) {
                // Named for the accessibility audit, which leaves contrast
                // on the inspector's translucent material, measured against
                // whatever is behind the window (AccessibilityAudit.swift).
                MixerInspector(model: model)
                    .inspectorColumnWidth(min: 260, ideal: 300)
                    .accessibilityIdentifier("Inspector")
            }
            .focusedSceneValue(\.player, model)
            // The binding the mixer's state lives in, not a new closure
            // each time the body runs; nil covers a song that can't play.
            .focusedSceneValue(\.mixerShown, model.cannotPlay ? nil : showsMixer)
            .onAppear { metronome?.open(model) }
            // The song in the window last in front is the one ⌘K, a step
            // and a sound answer for from a window with no song of its own.
            .onChange(of: appearsActive) { _, active in
                if active { metronome?.open(model) }
            }
            .onChange(of: model.phase.isReady) { _, ready in
                if ready, guitarOff { model.playWithGuitarOff() }
                if ready, let loopedPart { model.loop(loopedPart) }
            }
            .onChange(of: model.phase, initial: true) { loaded?(model.phase) }
            // A song that can't play has no mixer, so the one the player
            // keeps closes. An owner's stays as its owner keeps it: a
            // session's shows none for a song that can't play, and opens
            // again on its next step that can.
            .onChange(of: model.cannotPlay) { _, cannot in
                if cannot, ownersMixer == nil { showsOwnMixer = false }
            }
            .modifier(FollowsPitchOfA(model: model))
            // Undo of the song's tempo changes made here can't step back
            // past one made in another window.
            .onChange(of: corrector?.corrections.count) { heard, _ in
                model.tempoEditor?.endUndo(
                    ifChangedElsewhereAfter: heard ?? 0, ofSong: model.song.id)
            }
            .onChange(of: librarySong) { _, song in
                if let song { model.song = song }
            }
            .sheet(item: $renaming) { section in
                NameSheet(title: "Rename Section", initial: section.name) {
                    model.rename(section, to: $0)
                }
            }
            .sheet(isPresented: $model.isNamingLoop) {
                NameSheet(title: "Save Loop as Section", initial: "") {
                    model.saveLoop(as: $0)
                }
            }
            .task(id: model.attempts) {
                if recordsPlaying {
                    model.playRecorder = { [song = model.song, songStatus] in
                        songStatus?.recorder(forPlaying: song)
                    }
                }
                await model.load()
            }
            .task(id: songStatus?.timeRead(of: model.song)) {
                await songStatus?.readTime(on: model.song)
            }
            .onAppear {
                windowModels?.songOpened(model)
                for undo in lanesUndo { undo.open(on: undoManager) }
            }
            .onChange(of: undoManager) { _, undoManager in
                for undo in lanesUndo { undo.open(on: undoManager) }
            }
            .onDisappear {
                windowModels?.songClosed(model)
                metronome?.close(model)
                closing?(model)
                model.finishRecording()
                model.reportPlaying()
                model.saveNow()
                // Undo can't show what it changed once the song is closed.
                for undo in lanesUndo { undo.close() }
                model.tempoEditor?.close()
            }
            .onReceive(NotificationCenter.default.publisher(for: .songWillBeRemoved)) { note in
                if note.object as? Song.ID == model.song.id { model.stopForRemoval() }
            }
            .task(id: model.isPlaying) { await followPlayback() }
    }

    /// The person's time with the song, `time` once read; a line kept for
    /// it while it is first read, after the page shows, so nothing below
    /// moves as it comes.
    private func timeLine(_ time: SongTime?) -> some View {
        ZStack(alignment: .topLeading) {
            Text(" ").hidden().accessibilityHidden(true)
            if let time { Text(Self.describe(time)).lineLimit(2) }
        }
        .font(.callout)
    }

    /// Edit › Undo of changes to the song's chords, tab and lyrics,
    /// offered while it shows.
    private var lanesUndo: [UndoOffers] {
        [model.chordLane.undo, model.tabLane.undo, model.lyricsLane.undo]
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Loading the song…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let failure):
            // Named: the toolbar's title is hidden.
            EmptyStateView(
                title: "Can't Play “\(model.song.name)”", symbol: "waveform.slash",
                message: failure.message, actions: actions(for: failure))
        case .ready:
            // Scrolled when it doesn't fit: below a short window's bar,
            // the controls would be out of reach.
            ScrollView {
                ready.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 16) {
                CoverArtView(url: model.song.coverArt, fallbackSymbol: "music.note", size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.song.name).paneTitleStyle()
                    if let songStatus {
                        StatusControl(model: songStatus, song: model.song)
                        if let reached = songStatus.reached(model.song) {
                            Text(reached).font(.caption)
                        }
                    }
                    Label(recording.text, systemImage: recording.symbol)
                        .font(.callout)
                    if let songStatus, songStatus.person != nil {
                        timeLine(songStatus.times[model.song.id])
                    }
                    KeyLine(model: model, learn: learn)
                }
            }
            if !model.sections.all.isEmpty {
                SectionStrip(model: model, renaming: $renaming)
                SectionActions(model: model, section: model.currentSection, renaming: $renaming)
            }
            if model.chordLane.isShown {
                ChordLaneView(model: model)
            }
            PlayerWaveform(model: model)
            LoopRow(model: model)
            if model.tabLane.isShown {
                TabPanel(model: model)
            }
            if model.showsNotes {
                NotesPanel(model: model)
            }
            if model.showsLyrics {
                LyricsPanel(model: model)
            }
            PlayerControls(model: model)
            if model.guitarIsOff {
                HStack {
                    Label(
                        "The guitar part is off: play it yourself. " + Stem.noGuitarSaid,
                        systemImage: "guitars")
                    Button("Bring the Guitar Back") { model.bringGuitarBack() }
                }
            }
            // A sign of the muffled sound outside the inspector, with the
            // way back.
            if let band = model.focus {
                HStack {
                    Label("\(band.title) only: \(band.heard).", systemImage: "waveform")
                    Button("Hear the Whole Song") { model.focus = nil }
                }
            }
            TakesList(model: model)
        }
        .padding(24)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let practice {
            ToolbarItem(placement: .primaryAction) {
                // Titled: as an icon alone, a beginner didn't know it was
                // how to practice the song.
                Button("Practice This Song", systemImage: "checklist", action: practice)
                    .labelStyle(.titleAndIcon)
                    .help("Plan today's session with this song")
            }
        }
        // Not for a song that can't play: there is nothing to mix.
        if !model.cannotPlay {
            ToolbarItem(placement: .primaryAction) {
                let shown = showsMixer.wrappedValue
                Button(shown ? "Hide Mixer" : "Show Mixer", systemImage: "slider.vertical.3") {
                    showsMixer.wrappedValue.toggle()
                }
                .help(shown ? "Hide Mixer (⌥⌘I)" : "Show Mixer (⌥⌘I)")
            }
        }
    }

    /// Follows the play position while playing; the waveform's playhead
    /// reads it on every display frame itself.
    private func followPlayback() async {
        while model.isPlaying, !Task.isCancelled {
            model.refreshPosition()
            try? await Task.sleep(for: .milliseconds(33))
        }
        model.refreshPosition()
    }
}

extension PlayerView {
    /// What playing records now (docs/design.md, *Songs*: a banner says
    /// what is being recorded).
    fileprivate var recording: (text: String, symbol: String) {
        if !recordsPlaying { return ("In today's session", "checklist") }
        if songStatus?.status(of: model.song)?.canPlay == true {
            return ("Revisiting a song you can play", "arrow.counterclockwise")
        }
        return ("Just playing: counted as playing, not practice", "music.note")
    }

    /// "2 hr 10 min practiced, 35 min just playing, back 2 times since you could play it".
    static func describe(_ time: SongTime) -> String {
        func span(_ seconds: Double) -> String {
            Duration.seconds((seconds / 60).rounded() * 60).formatted(
                .units(allowed: [.hours, .minutes], width: .abbreviated))
        }
        var parts = [
            "\(span(time.practiceSeconds)) practiced", "\(span(time.playingSeconds)) just playing",
        ]
        if time.revisits > 0 {
            parts.append(
                "back \(time.revisits) \(time.revisits == 1 ? "time" : "times") since you could play it"
            )
        }
        return parts.joined(separator: ", ")
    }
}

/// Where the person is with a song. The four choices side by side when there
/// is room; otherwise the status and a Change button, so the player can get
/// narrow enough to leave room for the mixer.
private struct StatusControl: View {
    let model: SongStatusModel
    let song: Song
    @State private var isChoosing = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.pickerStyle(.segmented).fixedSize()
            picker.pickerStyle(.segmented).controlSize(.small).fixedSize()
            HStack {
                Text(model.status(of: song).map(SongStatusModel.title) ?? "Not sorted yet")
                Button("Change…") { isChoosing = true }
                    .popover(named: "Song status", isPresented: $isChoosing) {
                        picker.pickerStyle(.radioGroup).padding(12)
                    }
            }
        }
        // No minimum width of its own: otherwise the variant it picks sets
        // the player's minimum width, the split view resizes the player to
        // fit, the variant flips back, and AppKit stops the loop by
        // throwing (seen with the mixer open on CI's 1024-point screen).
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var picker: some View {
        Picker(
            "Status",
            selection: Binding(
                get: { model.status(of: song) },
                set: { if let status = $0 { model.set(status, for: song) } })
        ) {
            ForEach(SongProgress.Status.allCases, id: \.self) { status in
                Text(SongStatusModel.title(status)).tag(Optional(status))
            }
        }
        .labelsHidden()
    }
}

/// The takes recorded along with the song: each heard or not, or deleted.
/// A take plays at the speed it was recorded at.
private struct TakesList: View {
    let model: PlayerModel

    var body: some View {
        if let problem = model.recordingProblem {
            InputProblemView(problem: problem)
        }
        if let problem = model.takeProblem {
            TintedIconLabel.problem(problem)
        }
        if model.practicing == nil {
            // Record's refusal, the only take problem then, says so too.
            if model.takeProblem == nil { Text(PlayerModel.takesKeptForTheirPlayer) }
        } else if model.othersRecorded {
            // Theirs, which this person may have heard recorded, aren't
            // gone: each person's takes show only to them, and in what
            // they share, which is how a teacher hears a student's.
            Text(
                "Takes others recorded show when they're practicing, or in a report they share "
                    + "with their recordings.")
        }
        if !model.takes.isEmpty || !model.unreadableTakes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(model.takes.enumerated()), id: \.element.take.id) { index, kept in
                    HStack {
                        Toggle(
                            model.describe(kept, number: index + 1),
                            isOn: Binding(
                                get: { kept.isHeard },
                                set: { model.setHeard($0, take: kept.take.id) }))
                        Button("Delete Take \(index + 1)", systemImage: "trash") {
                            model.deleteTake(kept.take.id)
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    }
                }
                ForEach(model.unreadableTakes, id: \.id) { listed in
                    UnreadableTakeRow(listed: listed) { model.deleteTake(listed.id) }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Takes")
        }
    }
}

/// A take whose sound couldn't be read: said, with the way to delete it.
private struct UnreadableTakeRow: View {
    let listed: TakeFiles.Listed
    let delete: () -> Void

    private var recorded: String {
        listed.recordedAt.formatted(date: .abbreviated, time: .shortened)
    }

    var body: some View {
        HStack {
            Label(
                "The take from \(recorded) can't be played: its sound couldn't be read.",
                systemImage: "exclamationmark.triangle")
            Button("Delete the Take from \(recorded)", systemImage: "trash", action: delete)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}

extension PlayerView {
    /// What a song that can't load offers, the likeliest first: tracks
    /// that can't be read can be tried again, found in Finder or imported
    /// again; sound that won't start, tried again or set up in Sound
    /// settings.
    fileprivate func actions(for failure: PlayerModel.LoadFailure) -> [EmptyStateView.Action] {
        let tryAgain = EmptyStateView.Action(title: "Try Again", perform: model.tryAgain)
        let importing = importAgain.map { importAgain in
            EmptyStateView.Action(title: "Import Again…") { importAgain(model.song.name) }
        }
        switch failure {
        case .tracksUnreadable:
            let showInFinder = EmptyStateView.Action(title: "Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([model.stems.url(for: .drums)])
            }
            return [tryAgain, showInFinder, importing].compactMap { $0 }
        case .soundUnavailable:
            return [
                tryAgain,
                EmptyStateView.Action(
                    title: "Open Sound Settings", perform: SoundSettingsButton.open),
            ]
        }
    }
}

extension PlayerView {
    /// The narrowest a session lays the player out beside its steps, the
    /// mixer beside it: room for its title, its status and a Show checkbox
    /// a line. A floor, not the aim: there, the sidebar put away, it has
    /// about 320 points at CI's first window size. The session sets it,
    /// not the player: in the library the player is the split view's own
    /// column, where a minimum of its own stalled the app on CI as the
    /// mixer opened.
    static let minimumWidth: CGFloat = 240

    /// Whether the mixer shows: as the owner keeps it, else as the player
    /// does.
    fileprivate var showsMixer: Binding<Bool> { ownersMixer ?? $showsOwnMixer }

    /// The mixer, never beside a song that can't play.
    fileprivate var mixerShown: Binding<Bool> {
        Binding(
            get: { showsMixer.wrappedValue && !model.cannotPlay },
            set: { showsMixer.wrappedValue = $0 })
    }
}

/// Match Your Tuner follows a change of the tuner's A in Settings ›
/// Advanced now, not at the song's next visit.
private struct FollowsPitchOfA: ViewModifier {
    let model: PlayerModel
    @AppStorage(AppSettings.tuningPitch, store: AppSettings.store) private var pitchOfA =
        PitchOfA.standard.hertz

    func body(content: Content) -> some View {
        content.onChange(of: pitchOfA) { model.applyPitch() }
    }
}

#Preview("A song, loaded") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
}

#Preview("A song, loaded, with the time spent on it") {
    let library = PreviewLibrary.practiced()
    let status = SongStatusModel(
        for: library.person, journal: library.journal,
        problems: library.problems.owned(by: nil))
    return NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .environment(status)
    .frame(width: 900, height: 640)
}

#Preview("A song, loaded, dark") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
    .preferredColorScheme(.dark)
}

#Preview("A song, loaded, beside a session's steps on a small screen") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 380, height: 640)
}

#Preview("The mixer shown, beside a session's steps on CI's screen") {
    // CI's first window, 922 points wide, less the steps' 300 and their edge.
    NavigationStack {
        PlayerView(model: .preview(), mixerShown: .constant(true))
    }
    .frame(width: 621, height: 600)
}

#Preview("A song with a long title, loaded") {
    NavigationStack {
        PlayerView(
            model: .preview(PreviewLibrary.longTitleSong), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
}

#Preview("Can't reach the speakers") {
    NavigationStack {
        PlayerView(
            model: .failed(PreviewLibrary.typicalSong, .soundUnavailable), importAgain: { _ in })
    }
    .frame(width: 900, height: 640)
}

#Preview("Can't reach the speakers, dark") {
    NavigationStack {
        PlayerView(
            model: .failed(PreviewLibrary.typicalSong, .soundUnavailable), importAgain: { _ in })
    }
    .frame(width: 900, height: 640)
    .preferredColorScheme(.dark)
}

#Preview("Tracks that can't be read, a long title") {
    NavigationStack {
        PlayerView(
            model: .failed(PreviewLibrary.longTitleSong, .tracksUnreadable), importAgain: { _ in })
    }
    .frame(width: 900, height: 640)
}

#Preview("Takes: nobody practicing, the people not read, Record pressed") {
    let model = PlayerModel.preview(practicing: nil)
    model.takeProblem = PlayerModel.nobodyPracticing
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: others recorded some too") {
    let model = PlayerModel.preview()
    model.othersRecorded = true
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Takes: nothing to record from") {
    let model = PlayerModel.preview()
    model.recordingProblem = .noInput
    return TakesList(model: model)
        .frame(width: 720)
        .padding()
}

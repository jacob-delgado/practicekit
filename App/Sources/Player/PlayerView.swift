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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let recordsPlaying: Bool
    private let practice: (() -> Void)?
    /// Whether the mixer shows, kept by an owner that lays the player out
    /// beside more of its own; nil where the player keeps it.
    private let ownersMixer: Binding<Bool>?

    /// The player for `model`'s song, made once for as long as it shows
    /// (``SongPlayer``); a model already loaded (a preview's sample) is
    /// shown as it is. It takes `librarySong` as the library reads it
    /// again, when given. Outside a session, playing it is recorded as
    /// just playing and `practice` (when given) plans a session with it;
    /// in a session it is practice, recorded by the session, and a step on
    /// one part, `part`, loops it once the song is ready, as every part's
    /// loop is set (``PlayerModel/loop(_:)``). Its mixer shows as
    /// `mixerShown` says, where its owner lays it out beside more (a
    /// session, whose window puts its sidebar away for it), else as it
    /// keeps it itself.
    init(
        model: PlayerModel, librarySong: Song? = nil, recordsPlaying: Bool = true,
        guitarOff: Bool = false, part: SongFocus.Part? = nil, mixerShown: Binding<Bool>? = nil,
        importAgain: ((_ songName: String) -> Void)? = nil,
        loaded: ((PlayerModel.Phase) -> Void)? = nil,
        closing: ((PlayerModel) -> Void)? = nil,
        learn: ((ModalScale) -> Void)? = nil, practice: (() -> Void)? = nil
    ) {
        _model = State(initialValue: model)
        self.librarySong = librarySong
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
    private let librarySong: Song?

    /// The main window's columns, where the session's player keeps its
    /// floor beside the mixer; nil in a preview.
    @Environment(ColumnWidths.self) private var columnWidths: ColumnWidths?

    var body: some View {
        #if DEBUG
            let _ = UITestBodyRuns.count(.player)
        #endif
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
                MixerColumn(model: model, widths: columnWidths)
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
            .modifier(FollowsSongVolume(model: model))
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
                for undo in undoOffers { undo.open(on: undoManager) }
            }
            .onChange(of: undoManager) { _, undoManager in
                for undo in undoOffers { undo.open(on: undoManager) }
            }
            .onDisappear {
                windowModels?.songClosed(model)
                metronome?.close(model)
                closing?(model)
                model.finishRecording()
                model.reportPlaying()
                model.saveNow()
                // Undo can't show what it changed once the song is closed.
                for undo in undoOffers { undo.close() }
                model.tempoEditor?.close()
            }
            .onReceive(NotificationCenter.default.publisher(for: .songWillBeRemoved)) { note in
                if note.object as? Song.ID == model.song.id { model.stopForRemoval() }
            }
            .onReceive(NotificationCenter.default.publisher(for: SetupSaved.name)) { note in
                (note.object as? SetupSaved).map(model.follow)
            }
            .onReceive(NotificationCenter.default.publisher(for: PeopleModel.peopleChanged)) { _ in
                model.readWhetherOthersPractice()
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

    /// Edit › Undo of changes to the song's chords, tab and lyrics, and
    /// of a take's Delete, offered while it shows.
    private var undoOffers: [UndoOffers] {
        [model.chordLane.undo, model.tabLane.undo, model.lyricsLane.undo, model.takesUndo]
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
            header
            if !model.sections.all.isEmpty {
                SectionStrip(model: model, renaming: $renaming)
                SectionPlayingActions(model: model, renaming: $renaming)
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
            if let setup = model.setupIsTheirs { Text(setup) }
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
        // The section strip taking a row more, or one less, as a section
        // comes to lie inside another or stops: what's under it moves with
        // it, so the animation is the stack's, at once under Reduce
        // Motion. It follows the rows alone, so a change that keeps them, a
        // rename or Looks Right, animates nothing else changed with it.
        .animation(reduceMotion ? nil : .default, value: rowsBeneathTheForm)
    }

    /// How many rows the section strip has beneath the form's: none
    /// without sections too, so the strip's first row, found as a song
    /// first opens with its beats, key and chords, animates nothing that
    /// arrives with it.
    private var rowsBeneathTheForm: Int { max(model.sections.rows().count - 1, 0) }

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
                // A toggle, so it looks pressed while the mixer shows, and
                // VoiceOver says which, as Focus's does.
                Toggle("Mixer", systemImage: "slider.vertical.3", isOn: showsMixer)
                    .toggleStyle(.button)
                    .help(showsMixer.wrappedValue ? "Hide Mixer (⌥⌘I)" : "Show Mixer (⌥⌘I)")
            }
        }
    }

    /// Follows the play position while playing, which the whole song's
    /// playhead moves with; zoomed in, the waveform reads the player's own
    /// on every display frame.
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
/// is room; otherwise the status and a Change button, beside it or under
/// it, never cut short, so the player can get narrow enough to leave room
/// for the mixer.
private struct StatusControl: View {
    let model: SongStatusModel
    let song: Song
    @State private var isChoosing = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            picker.pickerStyle(.segmented).fixedSize()
            picker.pickerStyle(.segmented).controlSize(.small).fixedSize()
            HStack {
                status
                change
            }
            VStack(alignment: .leading, spacing: 4) {
                status
                change
            }
        }
        // No minimum width of its own: otherwise the variant it picks sets
        // the player's minimum width, the split view resizes the player to
        // fit, the variant flips back, and AppKit stops the loop by
        // throwing (seen with the mixer open on CI's 1024-point screen).
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var status: some View {
        Text(model.status(of: song).map(SongStatusModel.title) ?? "Not sorted yet")
    }

    /// Change…, its title whole: a push button cut to "Chan…" doesn't say
    /// what it does.
    private var change: some View {
        Button("Change…") { isChoosing = true }
            .fixedSize()
            .popover(named: "Song status", isPresented: $isChoosing) {
                picker.pickerStyle(.radioGroup).padding(12)
            }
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

extension PlayerView {
    /// The width the header lays the cover beside its words from: below
    /// it, the cover goes above them, so the words take the column's
    /// whole width. Beside the cover, at the player's floor, the status
    /// wrapped to three lines and cut Change… to "Chan…".
    static let headerSideBySide: CGFloat = 300

    /// The song's cover and what the player says of it: its title, status,
    /// recording, time spent and key, beside the cover where there's room.
    fileprivate var header: some View {
        let cover = CoverArtView(
            cover: model.song.coverArt, fallbackSymbol: "music.note", size: 56)
        return ViewThatFits(in: .horizontal) {
            // Measured at the width it lays out side by side from, never
            // at its words' own: a long title would stack it everywhere.
            HStack(spacing: 16) {
                cover
                headerWords
            }
            .frame(
                minWidth: 0, idealWidth: Self.headerSideBySide, maxWidth: .infinity,
                alignment: .leading)
            VStack(alignment: .leading, spacing: 12) {
                cover
                headerWords
            }
        }
        // No minimum width of its own, as the status's: the variant it
        // picks would set the player's, and the split view and the
        // variants would chase each other.
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }

    private var headerWords: some View {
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
    /// mixer beside it: room for its cover above its words, the status
    /// with Change… whole under it, and a Show checkbox a line; a long
    /// title wraps. A floor, not the aim: there, the sidebar put away, it has
    /// about 320 points at CI's first window size. The session sets it,
    /// not the player: in the library the player is the split view's own
    /// column, where a minimum of its own stalled the app on CI as the
    /// mixer opened.
    static let minimumWidth: CGFloat = 240

    /// Whether the mixer shows: as the owner keeps it, else as the player
    /// does.
    fileprivate var showsMixer: Binding<Bool> { ownersMixer ?? $showsOwnMixer }

    /// The mixer, never beside a song that can't play. Only a change the
    /// person makes is kept: the inspector closing as the song can't
    /// play, or as its owner shows none, says so back, and the mixer kept
    /// open would close for every song after.
    fileprivate var mixerShown: Binding<Bool> {
        Binding(
            get: { showsMixer.wrappedValue && !model.cannotPlay },
            set: { shown in
                guard shown != (showsMixer.wrappedValue && !model.cannotPlay) else { return }
                showsMixer.wrappedValue = shown
            })
    }
}

/// Match Your Tuner follows a change of the tuner's A in Settings ›
/// Advanced now, not at the song's next visit.
private struct FollowsPitchOfA: ViewModifier {
    let model: PlayerModel

    func body(content: Content) -> some View {
        content.onChange(of: model.preferences.pitchOfA) { model.followTunersA() }
    }
}

/// The song plays at the person's volume as it changes in another
/// window, not at its next load.
private struct FollowsSongVolume: ViewModifier {
    let model: PlayerModel

    func body(content: Content) -> some View {
        content.onChange(of: model.preferences.songVolume) { model.applySongVolume() }
    }
}

#Preview("A song, loaded") {
    NavigationStack {
        PlayerView(model: .preview(), learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 640)
}

#Preview("A song, loaded, others practicing here too") {
    let model = PlayerModel.preview()
    model.othersPractice = true
    model.othersRecorded = true
    return NavigationStack {
        PlayerView(model: model, learn: { _ in }, practice: {})
    }
    .frame(width: 900, height: 900)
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

// The player at its floor, the mixer open beside a session's steps: the
// cover above the words, Change… whole under the status.
#Preview("At the player's floor, a long title") {
    let library = PreviewLibrary.practiced()
    let status = SongStatusModel(
        for: library.person, journal: library.journal,
        problems: library.problems.owned(by: nil))
    return HStack(spacing: 0) {
        ForEach([PlayerView.minimumWidth, PlayerView.minimumWidth - 10], id: \.self) { width in
            NavigationStack {
                PlayerView(model: .preview(PreviewLibrary.longTitleSong), learn: { _ in })
            }
            .frame(width: width, height: 640)
            Divider()
        }
    }
    .environment(status)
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

/// The mixer in the inspector's column, its width read as it's laid out
/// and its widest where the session's player keeps its floor
/// (``ColumnWidths``): a view of its own, so a drag builds only it again.
private struct MixerColumn: View {
    let model: PlayerModel
    let widths: ColumnWidths?

    var body: some View {
        MixerInspector(model: model)
            // Inside the column's width, so the column takes it, as the
            // sidebar's must be.
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: { width in
                // Not as the column closes or opens, narrower than it goes.
                if width >= MixerInspector.minimumWidth { widths?.mixer = width }
            }
            .inspectorColumnWidth(
                min: MixerInspector.minimumWidth, ideal: MixerInspector.idealWidth,
                max: widths?.widestMixer ?? MixerInspector.maximumWidth
            )
            // Named for the accessibility audit, which leaves contrast on
            // the inspector's translucent material, measured against
            // whatever is behind the window (AccessibilityAudit.swift).
            .accessibilityIdentifier("Inspector")
    }
}

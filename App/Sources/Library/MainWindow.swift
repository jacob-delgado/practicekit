import Controllers
import Journal
import Library
import Pipeline
import PracticeVocabulary
import SongTempo
import SwiftUI
import Tuner
import UniformTypeIdentifiers

/// The main window: Import and the library in the sidebar, the selected
/// song's player or the Import screen in the detail area (HIG: "Sidebars").
/// Songs dropped anywhere on the window are queued for import.
struct MainWindow: View {
    @State private var library: LibraryModel
    @State private var imports: ImportModel
    @State private var exports: ExportModel
    /// Who's practicing: the journal's, shared with every window.
    private let people: PeopleModel
    /// Whether this window asks for a person to add.
    @State private var isAddingPerson = false
    /// The window's part in a switch of who's practicing, and all it
    /// keeps for the person practicing.
    @State private var models: WindowModels
    /// The song opened from Play to play along with, guitar part off.
    @State private var removal: SongRemoval
    private let tempoCorrector: TempoCorrector
    @State private var columns = NavigationSplitViewVisibility.all
    /// Whether the window shows a sheet, for the questions it asks with
    /// nothing done in it to wait for.
    @State private var sheetInWindow = SheetInWindow()
    /// The tuner this window opens on, if it is the first of a launch and
    /// Settings didn't turn it off, until it is left.
    @State private var launchTuner: LaunchTunerScreen
    @MainActor private static var tunedThisLaunch = false
    @Environment(TunerModel.self) private var tuner: TunerModel?
    @Environment(\.openWindow) private var openWindow
    @Environment(MetronomeModel.self) private var metronome
    private let journal: Journal?
    private let problems: LibraryProblems
    @FocusedValue(\.player) private var player

    /// The window on `open` and `journal`, importing with the app's
    /// `separation` model, showing `start` first: Today, unless a preview
    /// shows another screen.
    init(
        open: OpenLibrary, journal opened: OpenJournal, separation: SeparationModel,
        showing start: SidebarItem? = .today
    ) {
        _launchTuner = State(
            initialValue: LaunchTunerScreen(
                firstWindowThisLaunch: !Self.tunedThisLaunch,
                opensOnTuner: AppSettings.opensOnTunerAtLaunch))
        Self.tunedThisLaunch = true
        let problems = open.problems
        self.problems = problems
        let library = LibraryModel(location: open.location, problems: problems, showing: start)
        _library = State(initialValue: library)
        _exports = State(initialValue: ExportModel(library: library.location))
        _removal = State(
            initialValue: SongRemoval(
                location: library.location,
                people: { [people = opened.people] in people.takeOwners }
            )
        )
        journal = opened.journal
        tempoCorrector = opened.tempoCorrector
        people = opened.people
        _models = State(
            initialValue: WindowModels(on: open, journal: opened, offline: Self.isOffline))
        _imports = State(
            initialValue: ImportModel(library: library.location, separation: separation))
    }

    // In three parts, `columnsAndBar`, `presenting` and this, cut where the
    // type checker needs it rather than by meaning: the preview build, which
    // swaps every literal for one Xcode can edit live, can't type-check the
    // whole chain in time.
    var body: some View {
        presenting
            .modifier(
                SessionPresentation(
                    flow: sessions, today: today, player: player,
                    songs: library.songs, selection: $library.selection,
                    exists: { row in
                        guard case .song(let id) = row else { return true }
                        return library.songs.contains { $0.id == id && $0.isPlayable }
                    })
            )
            .task { await prepare() }
            // Built for whoever practices as it joins, and for each one
            // chosen after, in any window, until it closes.
            .onAppear {
                people.join(models)
                QuitSaves.shared.join(imports: imports, exports: exports)
            }
            .onDisappear { people.leave(models) }
            .background(
                WindowReader { [models, imports, sheetInWindow] window in
                    models.window = window
                    imports.endImports(whenClosing: window)
                    sheetInWindow.follow(window)
                }
            )
            .onChange(of: problems.retriesThatWorked) { models.personal.readAgain() }
            .environment(songStatus)
            .environment(models)
            .environment(tempoCorrector)
            .environment(scaleListener)
            // Focus puts the sidebar away; leaving Focus brings it back.
            .onChange(of: session?.isFocused) { _, focused in
                columns = focused == true ? .detailOnly : .all
            }
    }

    /// The columns and the bar below them, with the first part of the
    /// window's modifiers.
    private var columnsAndBar: some View {
        // The song's transport and the session's controls, on every screen,
        // below the columns rather than inset into them: the split view's
        // columns ignore a safe-area inset, so each screen and the sidebar's
        // foot were laid out under the bar.
        VStack(spacing: 0) {
            NavigationSplitView(columnVisibility: $columns) {
                sidebar
            } detail: {
                detail
                    // Everything shown of the person before goes with
                    // their models: sheets close, reads stop.
                    .id(models.personal.id)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("Detail")
            }
            LibraryProblemBanner(problems: problems)
            PlayerBar(
                player: player, session: session, rig: play,
                startSession: planSession,
                showPlay: { show(.play) })
        }
        .frame(minWidth: 760, minHeight: 560)
        .focusedSceneValue(\.importer, imports)
        // An object, never a closure: a closure is new on every redraw and
        // would redraw the menu bar and the window without end.
        .focusedSceneValue(\.rigs, play)
        .focusedSceneValue(\.setlistRun, setlistRun)
        .modifier(FollowsSession(sessions: sessions, play: play))
        // Playing along with a song is for that visit only. Another
        // screen opened, by a drop or a menu, leaves the launch tuner.
        .onChange(of: library.selection) { _, selection in
            if let song = models.personal.playingAlong, selection != .song(song) {
                models.personal.playingAlong = nil
            }
            leaveLaunchTuner()
        }
        .modifier(
            FollowsSetlists(
                selection: library.selection, setlists: setlists,
                run: Bindable(models.personal).setlistRun)
        )
        // A tempo corrected mid-session moves the tempo the coach's next
        // time steps from.
        .onChange(of: tempoCorrector.corrections.count) { session?.tempoMoved() }
        // A song whose sections have rigs switches the live rig as it plays.
        .onChange(of: player?.sectionRigSlot) { _, slot in
            if let slot, play.isPlaying { play.slot = slot }
        }
        // Tuned at launch in any window, this window's plan replans.
        .onChange(of: tuner?.launchTunedAt, initial: true) { models.launchTunedAt = $1 }
        .focusedSceneValue(\.library, library)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button("Back", systemImage: "chevron.backward") { library.goBack() }
                    .disabled(!library.history.canGoBack)
                    .help("Back (⌘[)")
                Button("Forward", systemImage: "chevron.forward") { library.goForward() }
                    .disabled(!library.history.canGoForward)
                    .help("Forward (⌘])")
            }
        }
    }

    /// `columnsAndBar` with the second part of the window's modifiers.
    private var presenting: some View {
        columnsAndBar
            .focusedSceneValue(\.exporter, exports)
            .sheet(item: Bindable(reportSharing).person) { person in
                if let journal {
                    ShareReportSheet(journal: journal, person: person, songs: library.songs)
                }
            }
            .focusedSceneValue(\.reportSharing, journal == nil ? nil : reportSharing)
            .modifier(
                AsksAboutOnlineLookups(
                    people: people, personal: models.personal, sheet: sheetInWindow)
            )
            .modifier(FindsCoverArt(library: library, allowed: people.currentLookups.coverArt))
            .environment(\.onlineLookups, people.currentLookups)
            .modifier(
                ReviewsThisWeek(
                    sharing: reportSharing, journal: journal, person: models.personal.person,
                    songs: library.songs)
            )
            .sheet(isPresented: $isAddingPerson) {
                PersonSheet(note: people.addingNote(for:)) { people.add(name: $0, role: $1) }
            }
            .modifier(
                PresentsExport(
                    exports: exports,
                    selected: library.selectedSong.flatMap { $0.isPlayable ? $0 : nil },
                    listing: library.listing, chooseFiles: imports.chooseFiles)
            )
            .onReceive(NotificationCenter.default.publisher(for: .controlAction)) { note in
                (note.object as? String).flatMap(ControlAction.init).map(perform)
            }
            .onReceive(NotificationCenter.default.publisher(for: .libraryChanged)) { _ in
                library.reload()
            }
            .modifier(FollowsRemoval(library: library, removal: removal))
            .dropDestination(for: URL.self) { files, _ in
                queue(files)
                return true
            }
            .fileImporter(
                isPresented: $imports.isChoosingFiles, allowedContentTypes: [.audio, .movie],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let files) = result { queue(files) }
            }
            .fileDialogMessage(imports.panelMessage.map { Text($0) })
            .modifier(AsksToDownload(imports: imports, sheet: sheetInWindow))
    }

    /// Whether the window's play, listen and looper models run offline:
    /// under UI test, so a test never waits on a device, and in a preview,
    /// where a click on Play must not open the microphone.
    private static var isOffline: Bool {
        #if DEBUG
            UITestLibrary.isActive || AppEntry.hostsPreviews
        #else
            false
        #endif
    }
}

// Debug only, as `OpenLibrary.empty()` is: Swift type-checks a preview in
// every build.
#if DEBUG
    /// The window on a new library in a temporary folder, `width` by
    /// `height`, with `songs` written into it, showing `start`, after
    /// `setUp` has had its way with the library's problems. Sam practices,
    /// having said no to online lookups, so nothing asks first or goes
    /// online, and played `practiced` for ten minutes an hour ago. No
    /// tuner: the window then skips the launch tuner and its microphone.
    @MainActor
    private func windowPreview(
        songs: [Song] = [], showing start: SidebarItem? = .today, width: CGFloat = 1100,
        height: CGFloat = 760, practiced: Song? = nil,
        setUp: (LibraryProblems) -> Void = { _ in }
    ) -> some View {
        let open = OpenLibrary.empty()
        let journal = OpenJournal.preview(on: open) { journal in
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try journal.setOnlineLookups(coverArt: false, lyrics: false, for: sam, at: .now)
            try writeSongs(songs, into: open.location.folder)
            if let practiced {
                try journal.recordPlay(
                    of: practiced.name, for: sam, from: .now - 3_600, seconds: 600)
            }
        }
        setUp(open.problems)
        return Group {
            if let journal {
                MainWindow(
                    open: open, journal: journal,
                    separation: SeparationModel(showing: .ready(PreviewLibrary.folder)),
                    showing: start)
            } else {
                JournalScreen(problem: .notOpened(.couldNotOpen), actions: .preview)
            }
        }
        .environment(MetronomeModel(offline: true))
        .frame(width: width, height: height)
    }

    /// Folders for `songs` as an import leaves them: a playable song's
    /// with empty stem files, another's with only its mixes.
    private func writeSongs(_ songs: [Song], into library: URL) throws {
        for song in songs {
            let folder = library.appending(path: song.name, directoryHint: .isDirectory)
            let files = folder.appending(path: song.isPlayable ? "stems" : "mixes")
            try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
            guard song.isPlayable else { continue }
            for stem in Stem.allCases {
                try Data().write(to: files.appending(path: "\(stem.rawValue).flac"))
            }
        }
    }

    #Preview("Empty library") {
        windowPreview()
    }

    #Preview("Empty library, dark") {
        windowPreview()
            .preferredColorScheme(.dark)
    }

    #Preview("Empty library, the smallest window") {
        windowPreview(width: 760, height: 560)
    }

    #Preview("A library of songs") {
        windowPreview(songs: PreviewLibrary.songs)
    }

    #Preview("A song that can't play") {
        windowPreview(
            songs: PreviewLibrary.songs, showing: .song(PreviewLibrary.stemsDeletedSong.id))
    }

    #Preview("No song chosen") {
        windowPreview(songs: PreviewLibrary.songs, showing: nil)
    }

    #Preview("No song chosen, a song practiced") {
        windowPreview(
            songs: PreviewLibrary.songs, showing: nil, practiced: PreviewLibrary.typicalSong)
    }

    #Preview("No song chosen, no songs yet") {
        windowPreview(showing: nil)
    }

    #Preview("A save that failed, said in the window") {
        windowPreview(songs: PreviewLibrary.songs) { problems in
            problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }
        }
    }
#endif

/// The sidebar: the screens, then the songs by group.
extension MainWindow {
    private var sidebar: some View {
        List(selection: sidebarSelection) {
            Section("Practice") {
                Label("Play", systemImage: "guitars")
                    .tag(SidebarItem.play)
                Label("Today", systemImage: "sun.max")
                    .tag(SidebarItem.today)
                Label("Progress", systemImage: "chart.line.uptrend.xyaxis")
                    .tag(SidebarItem.progress)
                Label("Journal", systemImage: "book.closed")
                    .tag(SidebarItem.journal)
            }
            Section("Library") {
                Label("Import", systemImage: "square.and.arrow.down")
                    .badge(imports.queue.items.filter { !$0.status.isSettled }.count)
                    .tag(SidebarItem.importSongs)
                Label("Setlists", systemImage: "music.note.list")
                    .tag(SidebarItem.setlists)
            }
            Section("Learn") {
                Label("Theory and Cards", systemImage: "books.vertical")
                    .tag(SidebarItem.learn)
                Label("Daily Quiz", systemImage: "checklist")
                    .tag(SidebarItem.quiz)
            }
            ForEach(songStatus.groups(of: library.songs), id: \.title) { group in
                Section(group.title) {
                    ForEach(group.songs) { song in
                        // In a stack of its own, tagged there: a row of
                        // this file's type crashes the list in a preview
                        // (App/CLAUDE.md, *Previews*).
                        HStack { songRow(song) }
                            .tag(SidebarItem.song(song.id))
                            .contextMenu { songMenu(song) }
                    }
                }
            }
        }
        .accessibilityIdentifier("Songs")
        .accessibilityLabel("Songs")
        // The list takes the space bar for itself (type-select), which would
        // hide the Playback menu's shortcut right after choosing a song or
        // a page.
        .onKeyPress(.space) { spaceInSidebar() }
        .safeAreaInset(edge: .top) {
            PersonMenu(model: people) { isAddingPerson = true }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            // At the foot of the sidebar, as in the approved design; also
            // in the app menu with ⌘,.
            SettingsLink {
                Label("Settings…", systemImage: "gearshape")
            }
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Library")
        .navigationSplitViewColumnWidth(min: 200, ideal: 240)
    }
}

extension MainWindow {
    /// Plays `setlist` through from its first song, at `pace`.
    private func playThrough(_ setlist: Setlist, at pace: SetlistRun.Pace) {
        let songs = setlist.songPaths.compactMap { path in
            library.songs.first { $0.relativePath == path && $0.isPlayable }
        }
        let run = SetlistRun(
            name: setlist.name, songs: songs, pace: pace,
            guitars: setlists.guitars(along: songs.map(\.relativePath)),
            end: { [weak personal = models.personal] in personal?.setlistRun = nil },
            open: { song in library.selection = .song(song.id) })
        models.personal.setlistRun = run
        run.start()
    }

    /// A song's row, its whole name in its help where the sidebar cuts it
    /// short. A song that can't play says so: its icon a crossed-out note,
    /// and in words in its help and to VoiceOver, which can't see the icon.
    private func songRow(_ song: Song) -> some View {
        // No color override: forcing a text color defeats the system's
        // selected-row style (dark text on blue fails contrast).
        Label {
            Text(song.name)
        } icon: {
            // The crossed-out note at the sidebar's own symbol size, not
            // shrunk into a cover's square.
            if song.isPlayable {
                CoverArtView(url: song.coverArt, fallbackSymbol: "music.note", size: 18)
            } else {
                Image(systemName: "music.note.slash").frame(width: 18)
            }
        }
        .help(
            song.isPlayable
                ? song.name
                : "\(song.name) can't play: its separated tracks are missing. Choose Import Again… in its menu to play it."
        )
        .accessibilityValue(song.isPlayable ? "" : "Can't play")
    }

    /// A song row's menu: import it again if it can't play, add it to a
    /// setlist, set how it's going, or move it to the Trash.
    @ViewBuilder
    private func songMenu(_ song: Song) -> some View {
        if !song.isPlayable {
            Button("Import Again…") { imports.chooseFile(of: song.name) }
            Divider()
        }
        Menu("Add to Setlist") {
            ForEach(setlists.setlists) { setlist in
                Button(setlist.name) { setlists.append([song], to: setlist) }
            }
            if !setlists.setlists.isEmpty { Divider() }
            Button("New Setlist with This Song") {
                setlists.add(named: "New Setlist", songs: [song])
                library.selection = .setlists
            }
        }
        .disabled(!song.isPlayable)
        Divider()
        ForEach(SongProgress.Status.allCases, id: \.self) { status in
            Button {
                songStatus.set(status, for: song)
            } label: {
                if songStatus.status(of: song) == status {
                    Label(SongStatusModel.title(status), systemImage: "checkmark")
                } else {
                    Text(SongStatusModel.title(status))
                }
            }
        }
        Divider()
        Button("Move to Trash…") { removal.ask(about: song) }
    }

    /// Space while the sidebar has the keys: what the Playback menu's
    /// Space does, for the song open or the Theory page's sound.
    private func spaceInSidebar() -> KeyPress.Result {
        if let player {
            player.togglePlay()
        } else if library.selection == .learn, let scale = learn.spaceScale {
            scaleListener.playOrStop(scale, click: metronome)
        } else {
            return .ignored
        }
        return .handled
    }

    /// Does what a pedal asked, on the song and session in this window.
    func perform(_ action: ControlAction) {
        switch action {
        case .clean, .miss, .previousStep, .nextStep, .stopSession: performOnSession(action)
        case .previousRig: play.step(by: -1)
        case .nextRig: play.step(by: 1)
        case .tuner: openWindow(id: "tuner")
        default:
            if let slot = action.rigSlot { play.slot = slot } else { performOnSong(action) }
        }
    }

    private func performOnSession(_ action: ControlAction) {
        switch action {
        case .clean: session?.record(.clean)
        case .miss: session?.record(.miss)
        case .previousStep: session?.previous()
        case .nextStep: session?.next()
        // A pedal can't click a dialog: its first press asks, a second stops.
        case .stopSession:
            if session?.isAskingToStop == true { session?.stop() } else { session?.askToStop() }
        default: break
        }
    }

    private func performOnSong(_ action: ControlAction) {
        switch action {
        case .playPause: models.openSong?.togglePlay()
        case .markLoopStart: models.openSong?.setLoopStart()
        case .markLoopEnd: models.openSong?.setLoopEnd()
        case .previousSection: models.openSong?.jumpToSection(forward: false)
        case .nextSection: models.openSong?.jumpToSection(forward: true)
        case .slower: models.openSong?.nudgeSpeed(.slower)
        case .faster: models.openSong?.nudgeSpeed(.faster)
        default: break
        }
    }

    /// What the sidebar shows chosen: nothing while the launch tuner
    /// shows, as it is none of its screens, so a click on any, Today's
    /// too, leaves the tuner for that screen.
    private var sidebarSelection: Binding<SidebarItem?> {
        Binding {
            launchTuner.isShown && tuner != nil ? nil : library.selection
        } set: { chosen in
            show(chosen)
        }
    }

    /// The screen the sidebar's selection shows; the tuner first at launch.
    /// No screen until the songs are first read: one shown before would
    /// take songs not read yet for none, offering to import some or
    /// planning the day without them.
    @ViewBuilder
    var detail: some View {
        if launchTuner.isShown, let tuner {
            LaunchTunerView(
                model: tuner,
                screen: Binding {
                    launchTuner
                } set: {
                    moveLaunchTuner(to: $0)
                })
        } else if case .listed = library.listing {
            screen(for: library.selection)
        } else {
            Color.clear
        }
    }

    @ViewBuilder
    private func screen(for selection: SidebarItem?) -> some View {
        switch selection {
        case .today:
            if let session {
                SessionView(
                    model: session, problems: problems, practicing: models.personal.practicing,
                    people: { [people] in people.everyone }, songs: library.songs,
                    importAgain: imports.chooseFile(of:))
            } else {
                TodayView(
                    model: today, songs: library.songs, start: startSession,
                    importSongs: imports.chooseFiles)
            }
        case .play:
            PlayView(
                model: play, along: playAlong, looper: looper, person: models.personal.person,
                songs: library.songs.filter(\.isPlayable),
                playSong: { song in
                    models.personal.playingAlong = song.id
                    library.selection = .song(song.id)
                },
                importSongs: imports.chooseFiles,
                startSession: planSession)
        case .learn:
            LearnView(
                model: learn, songs: library.songs.filter(\.isPlayable),
                openSong: { library.selection = .song($0.id) },
                practice: { drill in
                    today.choose(drill)
                    library.selection = .today
                })
        case .setlists:
            SetlistsView(
                model: setlists, songs: library.songs,
                play: { playThrough($0, at: $1) }, importAgain: imports.chooseFile(of:))
        case .quiz:
            QuizView(model: quiz)
        case .progress:
            PracticeProgressView(
                model: progress, songs: library.songs,
                startSession: planSession)
        case .journal:
            JournalView(
                model: journalScreen, songs: library.songs,
                startSession: planSession)
        case .importSongs:
            ImportView(model: imports)
        case .song, nil:
            songScreen
        }
    }

    /// What a song whose tracks are missing says. An import of the file it
    /// came from goes into its folder, keeping every other file there, and
    /// the journal keeps its practice by that folder.
    private static let cantPlay =
        "This song's separated tracks are missing. Importing the file it came from again makes "
        + "them anew and keeps its sections, chords, takes and practice."

    @ViewBuilder
    private var songScreen: some View {
        if library.songs.isEmpty {
            EmptyStateView(
                title: "No Songs Yet", symbol: "music.note.list",
                message: "Drag songs into this window, or click Import Songs.",
                actions: [.init(title: "Import Songs…", perform: imports.chooseFiles)])
        } else if let song = library.selectedSong {
            if let stems = song.stems {
                PlayerView(
                    song: song, stems: stems, problems: problems,
                    practicing: models.personal.practicing,
                    people: { [people] in people.everyone },
                    guitarOff: models.personal.playingAlong == song.id,
                    importAgain: imports.chooseFile(of:),
                    // A song it couldn't open takes no runs, on any screen.
                    loaded: { session?.playerLoaded(song.relativePath, phase: $0) },
                    // Showing the session step's song, it plays for the
                    // step: a run marked after it closes takes in what
                    // it played.
                    closing: { session?.songPagePlayerClosing($0) },
                    learn: { key in
                        learn.choose(key)
                        library.selection = .learn
                    },
                    practice: {
                        today.chooseSong(song.relativePath)
                        planSession()
                    }
                )
                .environment(setlistRun?.current?.id == song.id ? setlistRun : nil)
                .id(song.id)
            } else {
                EmptyStateView(
                    title: "Can't Play This Song", symbol: "waveform.slash",
                    message: Self.cantPlay,
                    actions: [.init(title: "Import Again…") { imports.chooseFile(of: song.name) }])
            }
        } else {
            EmptyStateView(
                title: "Choose a Song", symbol: "music.note",
                message:
                    "Pick a song from the sidebar to practice with it, or plan a session in Today.",
                actions: noSongChosenActions
            )
            .task { songStatus.readLastTimes() }
        }
    }

    /// With no song chosen: on with the song practiced last, if one can
    /// play, and Today. The first is the default, but not while a session
    /// is on, whose Return marks a run clean.
    private var noSongChosenActions: [EmptyStateView.Action] {
        let isDefault: KeyboardShortcut? = session == nil ? .defaultAction : nil
        guard let song = songStatus.practicedLast(among: library.songs) else {
            return [.init(title: "Go to Today", shortcut: isDefault) { show(.today) }]
        }
        return [
            .init(title: "Continue \(song.name)", shortcut: isDefault) {
                library.selection = .song(song.id)
            },
            .init(title: "Go to Today") { show(.today) },
        ]
    }
}

/// Importing songs: files dropped or opened, and the separation model.
extension MainWindow {
    private func queue(_ files: [URL]) {
        imports.add(files)
        library.selection = .importSongs
    }

    private func prepare() async {
        #if DEBUG
            if UITestLibrary.isActive { await UITestImport.catchTracksAside(in: library.location) }
        #endif
        // First, so a song whose tracks a crash left aside lists whole.
        let swept = await imports.sweepEarlierLaunches()
        if let sentence = swept.sentence { problems.tell(sentence, showing: swept.trashed) }
        library.reload()
        imports.onImported = { [library] in library.reload() }
        await imports.lookForTheTrash()
        #if DEBUG
            if UITestLibrary.isActive {
                if UITestImport.downloadsTheModelAtLaunch {
                    await imports.separation.download()
                } else {
                    await imports.separation.lookOnDisk()
                }
                let files = UITestImport.files(from: ProcessInfo.processInfo.environment)
                if !files.isEmpty { queue(files) }
                return
            }
        #endif
        await imports.separation.lookOnDisk()
    }
}

/// Leaving the tuner the window opens on for another screen.
extension MainWindow {
    /// Shows `item`, leaving the launch tuner for it: a screen chosen
    /// while the tuner shows, the one under it too, is the person's way
    /// past it.
    fileprivate func show(_ item: SidebarItem?) {
        leaveLaunchTuner()
        library.selection = item
    }

    /// Leaves the launch tuner, if it shows, without "I'm in Tune" or
    /// Skip: the guitar is in tune if the last string heard was.
    fileprivate func leaveLaunchTuner() {
        var next = launchTuner
        next.screenChosen()
        moveLaunchTuner(to: next)
    }

    /// Moves the launch tuner on to `next`, doing what leaving it asks:
    /// Play opens with the person's rig (docs/design.md, *Opening the
    /// app*), on if they said they are in tune.
    fileprivate func moveLaunchTuner(to next: LaunchTunerScreen) {
        guard next != launchTuner else { return }
        launchTuner = next
        guard case .left(let leaving) = next else { return }
        switch leaving {
        case .toPlay(let recordsTheGuitarTuned):
            library.selection = .play
            play.load(for: people.current)
            if recordsTheGuitarTuned {
                play.startAfterTuning()
                tuner?.tunedAtLaunch()
            }
        case .forAScreen:
            tuner?.leftLaunchTuner()
        }
    }
}

/// The window's models, kept by its part in a switch of who's practicing
/// (``WindowModels``): the person's are built anew for each one chosen.
extension MainWindow {
    fileprivate var sessions: SessionFlow { models.sessions }
    fileprivate var play: PlayModel { models.play }
    fileprivate var looper: LooperModel { models.looper }
    fileprivate var playAlong: PlayAlongModel { models.playAlong }
    fileprivate var scaleListener: ScaleListener { models.scaleListener }
    fileprivate var today: TodayModel { models.personal.today }
    fileprivate var journalScreen: JournalModel { models.personal.journalScreen }
    fileprivate var progress: ProgressModel { models.personal.progress }
    fileprivate var learn: LearnModel { models.personal.learn }
    fileprivate var quiz: QuizModel { models.personal.quiz }
    fileprivate var setlists: SetlistsModel { models.personal.setlists }
    fileprivate var setlistRun: SetlistRun? { models.personal.setlistRun }
    fileprivate var songStatus: SongStatusModel { models.personal.songStatus }
    fileprivate var reportSharing: ReportSharing { models.personal.reportSharing }
}

/// Starting a guided session.
extension MainWindow {
    /// The window's session, if one is on.
    fileprivate var session: SessionModel? { sessions.session }

    /// Goes to Today to plan a session, remembering where from.
    fileprivate func planSession() {
        sessions.plan(from: library.selection)
        show(.today)
    }

    fileprivate func startSession() {
        sessions.start(
            person: models.personal.person, today: today, songs: library.songs, stepClick: metronome
        )
    }
}

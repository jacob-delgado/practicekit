import AppKit
import Combine
import Library
import Pipeline
import Practice
import SwiftUI

/// Offers the person's setlists to the Song menu to add to; ends a run
/// through one when the window goes anywhere but the song it is playing.
struct FollowsSetlists: ViewModifier {
    let selection: SidebarItem?
    let setlists: SetlistsModel
    @Binding var run: SetlistRun?

    func body(content: Content) -> some View {
        content
            .onChange(of: selection) { _, selection in
                if let current = run, selection != current.current.map({ .song($0.id) }) {
                    current.stop()
                    run = nil
                }
            }
            .focusedSceneValue(\.setlists, setlists)
    }
}

/// What imports left aside, settled again as the library may have come
/// back: as a disk mounts, or as a Try Again works. The window's opening
/// sweep is `MainWindow.prepare()`'s; this one brings back what this run's
/// own imports couldn't settle as the library's disk went away, without
/// waiting for another window to open.
struct SweepsWhatImportsLeft: ViewModifier {
    let imports: ImportModel
    let problems: LibraryProblems
    let library: LibraryModel
    /// How often the library may have come back since the window opened.
    @State private var comebacks = 0

    func body(content: Content) -> some View {
        content
            .onReceive(
                NSWorkspace.shared.notificationCenter.publisher(
                    for: NSWorkspace.didMountNotification)
            ) { _ in comebacks += 1 }
            .onChange(of: problems.retriesThatWorked) { comebacks += 1 }
            .task(id: comebacks) {
                guard comebacks > 0 else { return }
                let swept = await imports.sweepEarlierLaunches()
                if let sentence = swept.sentence { problems.tell(sentence, showing: swept.trashed) }
                library.reload()
            }
    }
}

/// While the window's session runs, the rig counts its playing as the
/// session's.
struct FollowsSession: ViewModifier {
    let sessions: SessionFlow
    let play: PlayModel

    func body(content: Content) -> some View {
        content
            .onChange(of: sessions.isUnderway) { _, underway in
                play.sessionChanged(running: underway)
            }
    }
}

/// A song whose sections have rigs switches the live rig as it plays.
/// A modifier of its own, as the section's rig is read only for this:
/// read in the window's body, every change of it would build the whole
/// window again.
struct FollowsSectionRigs: ViewModifier {
    let player: PlayerModel?
    let play: PlayModel

    func body(content: Content) -> some View {
        content
            .onChange(of: player?.sectionRigSlot) { _, slot in
                if let slot, play.isPlaying { play.slot = slot.rawValue }
            }
    }
}

/// The window's sidebar put away while its session needs the width
/// (``SessionRoom``): Focus, or the mixer kept open, each the person's
/// choice and only on the session's screen; the steps and their coach
/// stay where they are. As neither holds, the sidebar is as the person
/// left it (``SidebarHold``).
struct SidebarGivesWay: ViewModifier {
    let session: SessionModel?
    /// Whether the window shows the session's screen, Today.
    let onTheSessionsScreen: Bool
    @Binding var columns: NavigationSplitViewVisibility
    @State private var hold = SidebarHold<NavigationSplitViewVisibility>.persons

    func body(content: Content) -> some View {
        content
            .onChange(of: room) { earlier, now in
                (hold, columns) = hold.roomChanged(from: earlier, to: now, shown: columns)
            }
            .onChange(of: columns) { _, shown in hold = hold.columnsChanged(to: shown) }
    }

    private var room: SessionRoom {
        SessionRoom(of: session, onTheSessionsScreen: onTheSessionsScreen)
    }
}

/// The window kept wide enough, while the mixer is kept open on the
/// session's screen, for the sidebar as it came in, the steps' panel, the
/// player at its floor (``PlayerView/minimumWidth``) and the mixer as it
/// opened, side by side, never past its screen
/// (``SessionRoom/leastWindowWidth(beside:sidebar:in:)``): the window
/// grows as the person opens the mixer, as an inspector's column is never
/// laid over the content, and holds still from a step with a song to one
/// without. A divider dragged never resizes it: each column counts as it
/// came in, and stops at the player's floor as it's dragged
/// (``ColumnWidths``). It grows right, as windows do, and left for a
/// sidebar coming in, so nothing in it moves, each only as far as its
/// screen allows (``SessionRoom/anchorToGrow(_:to:leading:within:)``). As
/// the mixer closes, or the session ends, it gives back the width it took,
/// unless the person resized the window meanwhile. Full screen, the Mac
/// sizes the window; elsewhere its own minimum holds.
struct RoomForTheSessionsMixer: ViewModifier {
    let session: SessionModel?
    /// Whether the window shows the session's screen, Today.
    let onTheSessionsScreen: Bool
    /// The window's columns, the sidebar's among them unless put away:
    /// read here, so showing the sidebar runs this, not the window's body.
    @Binding var columns: NavigationSplitViewVisibility
    /// The columns' widths as laid out, read only as the columns or the
    /// room change, and told what the window shows beside the player.
    let widths: ColumnWidths
    /// The window's models, its window among them, whose screen it stays
    /// on: read here for the same reason.
    let models: WindowModels
    /// Where the window is, read again as it moves to another screen, the
    /// screens change, or it goes full screen or back: nothing in SwiftUI
    /// runs this body then. Nil until the first of those, the window read
    /// as the body runs.
    @State private var space: WindowSpace?
    @State private var growth = RoomGrowth()
    /// The sidebar's and the mixer's widths as the room last counted
    /// them: the sidebar as it came in or the room changed, the mixer as
    /// the sidebar came in beside it or as it closed, the width it opens
    /// at again; never as either is dragged, so a drag never resizes the
    /// window.
    @State private var countedSidebar = Double(SidebarWidth.ideal)
    @State private var countedMixer = Double(MixerInspector.idealWidth)

    /// The steps' panel and its divider, the player at its floor and the
    /// mixer as the room counted it.
    private var beside: Double { Double(ColumnWidths.stepsAndPlayer) + countedMixer }

    func body(content: Content) -> some View {
        let least = leastWidth
        return
            content
            .onGeometryChange(for: Double.self) {
                $0.size.width
            } action: {
                widths.window = $0
            }
            .frame(minWidth: least.map { CGFloat($0) })
            .windowResizeAnchor(anchor(growingTo: least))
            // As the least changes, before the window grows to it.
            .onChange(of: least) { _, asked in growth.grows(window, to: asked) }
            .onChange(of: columns) { earlier, _ in
                countedSidebar = widths.sidebar
                // The sidebar coming in beside the mixer, laid out open.
                if room.mixer, earlier == .sidebarAway { countedMixer = widths.mixer }
            }
            .onChange(of: room) { countedSidebar = widths.sidebar }
            // As the mixer closes, before its column narrows away: read
            // later, it opens again at its least.
            .onChange(of: room.mixer) { _, open in
                if !open { countedMixer = widths.mixer }
            }
            .onChange(of: besideThePlayer, initial: true) { widths.beside = besideThePlayer }
            .onChange(of: least, initial: true) { widths.least = least }
            .onReceive(windowResizes) { note in
                if let window, note.object as? NSWindow === window { growth.resized(window) }
            }
            .onInteractiveResizeChange { resizing in
                if resizing { growth.forget() }
            }
            .onChange(of: session?.mixerKeptOpen == true) { _, open in
                if !open { growth.giveBack(models.window) }
            }
            .onReceive(windowMoves) { _ in readSpace() }
            .onReceive(screensChange) { _ in readSpace() }
    }

    private var window: NSWindow? { models.window }

    private var room: SessionRoom {
        SessionRoom(of: session, onTheSessionsScreen: onTheSessionsScreen)
    }

    /// What the window shows beside the player on the session's screen,
    /// nil elsewhere.
    private var besideThePlayer: ColumnWidths.Beside? {
        guard session != nil, onTheSessionsScreen else { return nil }
        return ColumnWidths.Beside(sidebar: columns != .sidebarAway, mixer: room.mixer)
    }

    private var leastWidth: Double? {
        room.leastWindowWidth(
            beside: beside,
            sidebar: columns == .sidebarAway ? nil : countedSidebar,
            in: space ?? Self.space(of: window))
    }

    /// The point of the window that holds still as it grows to `least`,
    /// read from its frame before it grows: nil, the Mac's own, unless it
    /// grows. A sidebar coming in grows it left, the rest right.
    private func anchor(growingTo least: Double?) -> UnitPoint? {
        guard let least, let window, let screen = window.screen?.visibleFrame else { return nil }
        let frame = window.frame
        let left = SessionRoom.leftGrowth(
            from: Double(frame.width), to: least, beside: min(beside, least),
            sidebarLeast: Double(SidebarWidth.least))
        return SessionRoom.anchorToGrow(
            Double(frame.minX)...Double(frame.maxX), to: least, leading: left,
            within: Double(screen.minX)...Double(screen.maxX)
        ).map { UnitPoint(x: $0, y: 0) }
    }

    /// Where `window` is: full screen, or on its screen, nil before it is.
    private static func space(of window: NSWindow?) -> WindowSpace? {
        guard let window else { return nil }
        if window.styleMask.contains(.fullScreen) { return .fullScreen }
        return window.screen.map { .screen(width: Double($0.visibleFrame.width)) }
    }

    private func readSpace() {
        let now = Self.space(of: window)
        if now != space { space = now }
        // Full screen keeps its own frame, and gives the window's back
        // as it leaves.
        if now == .fullScreen { growth.forget() }
    }

    /// Any window moved to another screen, or in or out of full screen:
    /// this one is read again.
    private var windowMoves: some Publisher<Notification, Never> {
        let center = NotificationCenter.default
        return center.publisher(for: NSWindow.didChangeScreenNotification)
            .merge(with: center.publisher(for: NSWindow.didEnterFullScreenNotification))
            .merge(with: center.publisher(for: NSWindow.didExitFullScreenNotification))
    }

    /// Any window resized: this one's growth is read off its frame.
    private var windowResizes: NotificationCenter.Publisher {
        NotificationCenter.default.publisher(for: NSWindow.didResizeNotification)
    }

    /// A screen added, taken away or resized, or the Dock moved.
    private var screensChange: NotificationCenter.Publisher {
        NotificationCenter.default.publisher(
            for: NSApplication.didChangeScreenParametersNotification)
    }
}

/// The widths the main window's columns are laid out at, read as they
/// change, and how wide the sidebar and the mixer may be dragged: on the
/// session's screen each stops where the player beside the steps would go
/// under its floor (``SessionRoom/widestColumn(inWindow:beside:other:least:most:)``),
/// as the split view stops neither at what fits inside, and the window
/// never resizes for a drag. Read only by each column's own width, so a
/// drag or a resize builds nothing else again.
@MainActor @Observable
final class ColumnWidths {
    /// What the window shows beside the player on the session's screen:
    /// the sidebar, unless put away, and the mixer, kept open.
    struct Beside: Equatable {
        let sidebar: Bool
        let mixer: Bool
    }

    /// The steps' panel and its divider, and the player at its floor. The
    /// panel's 300 is `StepsPanel`'s frame in SessionView.swift: the two
    /// change together.
    static let stepsAndPlayer = 300 + 1 + PlayerView.minimumWidth

    /// The window's width, as its content lays out.
    var window: Double = 0
    /// The least the session's room asks of the window, which it grows
    /// to: counted before it has, so the mixer opening isn't held to the
    /// width the window had.
    var least: Double?
    /// The sidebar's width as laid out, kept while it's put away.
    var sidebar = Double(SidebarWidth.ideal)
    /// The mixer's width as laid out, kept while it's closed: it opens
    /// again at that width.
    var mixer = Double(MixerInspector.idealWidth)
    /// What the window shows beside the player, nil off the session's
    /// screen, where neither column stops for it.
    var beside: Beside?

    /// The widest the sidebar is dragged: nil, the split view's own, off
    /// the session's screen.
    var widestSidebar: CGFloat? {
        guard let beside, let room = room else { return nil }
        return CGFloat(
            SessionRoom.widestColumn(
                inWindow: room, beside: Double(Self.stepsAndPlayer),
                other: beside.mixer ? mixer : 0, least: Double(SidebarWidth.least)))
    }

    /// The widest the mixer is dragged: its own widest off the session's
    /// screen.
    var widestMixer: CGFloat {
        guard let beside, let room = room else { return MixerInspector.maximumWidth }
        return CGFloat(
            SessionRoom.widestColumn(
                inWindow: room, beside: Double(Self.stepsAndPlayer),
                other: beside.sidebar ? sidebar : 0,
                least: Double(MixerInspector.minimumWidth),
                most: Double(MixerInspector.maximumWidth)))
    }

    /// The window's width, or the least it is growing to; nil before it's
    /// laid out.
    private var room: Double? {
        guard window > 0 else { return nil }
        return max(window, least ?? 0)
    }
}

/// The sidebar's column width, its widest where the session's player
/// keeps its floor (``ColumnWidths``): a modifier of its own, so a drag
/// builds only it again. Outside the sidebar's width reading, so the
/// column takes it: inside, the column was laid out at 144 points, under
/// its least.
struct SidebarColumnWidth: ViewModifier {
    let widths: ColumnWidths

    func body(content: Content) -> some View {
        content.navigationSplitViewColumnWidth(
            min: SidebarWidth.least, ideal: SidebarWidth.ideal, max: widths.widestSidebar)
    }
}

/// What the session's room grew the window by, to give back as the
/// mixer closes (``RoomGrown``): its frame before the room first asked it
/// to grow, and the frame it took at the width last asked, read off the
/// window as it resizes. Written as the room's least changes and as the
/// window resizes, never by a body, so an object nothing observes.
@MainActor
final class RoomGrowth {
    private var grown: RoomGrown?

    /// The room asks `window` for `least`, before it grows to it.
    func grows(_ window: NSWindow?, to least: Double?) {
        guard let window, let least else { return }
        if grown != nil {
            grown?.ask(least)
        } else if least > Double(window.frame.width) + 0.5 {
            grown = RoomGrown(before: Self.span(of: window), asked: least)
        }
    }

    /// `window` resized: the room's growth, at the width it asked.
    func resized(_ window: NSWindow) {
        grown?.took(Self.span(of: window))
    }

    /// Narrows `window` by what the room grew it by, on the sides it
    /// grew, unless the person has resized it since.
    func giveBack(_ window: NSWindow?) {
        defer { forget() }
        guard let window, let back = grown?.givenBack(from: Self.span(of: window)) else { return }
        var frame = window.frame
        frame.origin.x = back.lowerBound
        frame.size.width = back.upperBound - back.lowerBound
        window.setFrame(frame, display: true, animate: true)
    }

    /// Nothing to give back: the person resized the window, or it went
    /// full screen.
    func forget() {
        grown = nil
    }

    private static func span(of window: NSWindow) -> ClosedRange<Double> {
        Double(window.frame.minX)...Double(window.frame.maxX)
    }
}

extension SessionRoom {
    /// The room `session` needs, on its screen or not,
    /// `onTheSessionsScreen`: the person's own choices, Focus and the
    /// mixer kept open, never what the step shows.
    @MainActor
    init(of session: SessionModel?, onTheSessionsScreen: Bool) {
        self.init(
            focus: session?.isFocused == true, mixerKeptOpen: session?.mixerKeptOpen == true,
            onTheSessionsScreen: onTheSessionsScreen)
    }
}

/// The split view's columns with the sidebar put away, for the session's
/// hold on it. Retroactive, safely: the protocol is the package's own,
/// which SwiftUI can't know, so no conformance of its own can clash.
extension NavigationSplitViewVisibility: @retroactive SidebarColumns {
    /// The detail alone: the sidebar's column hidden.
    public static var sidebarAway: Self { .detailOnly }
}

/// Moving songs to the Trash from the window, asked as everywhere, for its
/// sidebar and the Song menu; a song going to the Trash from anywhere
/// closes here first, so nothing of it is written after its folder has
/// gone; one asked back from no window is put back here.
struct FollowsRemoval: ViewModifier {
    let library: LibraryModel
    let removal: SongRemoval

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .songWillBeRemoved)) { note in
                if let id = note.object as? Song.ID, library.selection == .song(id) {
                    library.selection = nil
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .songAskedBack)) { note in
                if let id = note.object as? Song.ID {
                    removal.putBack(asked: id, among: library.trashed)
                }
            }
            .modifier(ConfirmsSongRemoval(removal: removal))
            .focusedSceneValue(\.songRemoval, removal)
    }
}

/// Songs' files dropped on the window go to Import, and while they are
/// dragged over it the window shows it will take them: the HIG asks a
/// drop's destination to say so before the drop, which "Drop Songs Here"
/// can't where Import isn't showing. Only audio and video, which Import
/// takes, light it; a document, a picture or a link doesn't. A song the
/// drop couldn't give is named in the window's notice, with what to do.
struct TakesDroppedSongs: ViewModifier {
    let queue: ([URL]) -> Void
    let problems: LibraryProblems
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .onDrop(of: DroppedSongFile.contentTypes, isTargeted: $isTargeted) { items in
                // Begun here: a drop's items can be read only until this
                // returns, and a file lent for the drop only in its handler.
                let songs = DroppedSongFile.reading(items)
                guard !songs.isEmpty else { return false }
                Task { take(await songs.taken()) }
                return true
            }
            .overlay {
                if isTargeted { DropHighlight() }
            }
    }

    /// Queues the songs' files the drop gave, and says which it couldn't
    /// give. A drop that gave none queues nothing, so the window stays
    /// where it is.
    private func take(_ taken: DroppedSongs.Taken) {
        if !taken.files.isEmpty { queue(taken.files.map(\.url)) }
        if let notice = taken.notice { problems.tell(notice, showing: []) }
    }
}

/// File › Import Songs…'s Open panel, the songs' files chosen going to
/// Import. A panel that couldn't open them says so in an alert, whose
/// Choose Again… opens it again, as the sentence asks.
struct ChoosesSongFiles: ViewModifier {
    @Bindable var imports: ImportModel
    let queue: ([URL]) -> Void
    /// What the panel couldn't do, while said.
    @State private var notOpened: String?

    func body(content: Content) -> some View {
        content
            .fileImporter(
                isPresented: $imports.isChoosingFiles, allowedContentTypes: [.audio, .movie],
                allowsMultipleSelection: true
            ) { result in
                let taken = ChosenSongFiles.taken(result)
                if let said = taken.sentence {
                    notOpened = said
                } else {
                    queue(taken.files)
                }
            }
            .fileDialogMessage(imports.panelMessage.map { Text($0) })
            .alert(Self.notOpenedTitle, isPresented: isSaying, presenting: notOpened) { _ in
                Button("Choose Again…") {
                    // On the next turn, once the alert has closed, for the
                    // panel to open in its place.
                    Task { imports.isChoosingFiles = true }
                }
                .keyboardShortcut(.defaultAction)
                Button("Cancel", role: .cancel) {}
            } message: { said in
                Text(said)
            }
    }

    /// Whether the alert shows; closed, it says nothing more.
    private var isSaying: Binding<Bool> {
        Binding {
            notOpened != nil
        } set: {
            if !$0 { notOpened = nil }
        }
    }
}

/// The window's edge in the accent color, the mark of a drop's
/// destination: drawn over the window without taking its clicks, and
/// left out of what VoiceOver reads, which says a drop itself.
struct DropHighlight: View {
    var body: some View {
        ConcentricRectangle(corners: .concentric(minimum: 10), isUniform: true)
            .stroke(.tint, lineWidth: 3)
            .padding(3)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

#Preview("Files dragged over the window") {
    EmptyStateView(
        title: "Drop Songs Here", symbol: "square.and.arrow.down",
        message:
            "Drag songs (M4A, MP3, WAV, FLAC, AIFF) or videos (MOV, MP4) into this window, or click Import Songs."
    )
    .frame(width: 760, height: 560)
    .overlay { DropHighlight() }
}

extension ChoosesSongFiles {
    /// The title of the alert the Open panel's failure shows.
    static let notOpenedTitle = "Couldn't Open the Files"
}

#if DEBUG
    #Preview("Files the Open panel couldn't open") {
        AlertWords(
            title: ChoosesSongFiles.notOpenedTitle,
            message: ChosenSongFiles.taken(.failure(CocoaError(.fileReadNoPermission))).sentence
                ?? "",
            buttons: ["Choose Again…", "Cancel"])
    }
#endif

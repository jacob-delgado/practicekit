import AppKit
import Combine
import Practice
import SwiftUI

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

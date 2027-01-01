/// Where the window is, for the room the session's mixer asks of it.
public enum WindowSpace: Equatable, Sendable {
    /// On a screen whose visible width is `width`: the window grows to
    /// the room, never past it.
    case screen(width: Double)
    /// Full screen, or a tile of full-screen Split View: the Mac sizes
    /// the window, so the room asks nothing of it.
    case fullScreen
}

/// Why a session needs the window's width: the person's own two choices
/// on the session's screen, Focus and the mixer kept open, each counted
/// only while the window shows that screen. Whether the step's player
/// shows the mixer doesn't count, so the window holds still from a step
/// with a song to one without.
public struct SessionRoom: Equatable, Sendable {
    /// Focus is on, on the session's screen.
    public let focus: Bool
    /// The mixer is kept open, on the session's screen.
    public let mixer: Bool

    /// The room a session needs in Focus or not, `focus`, with the mixer
    /// kept open or not, `mixerKeptOpen`, on its own screen; none where
    /// the window shows another, `onTheSessionsScreen` false.
    public init(focus: Bool, mixerKeptOpen: Bool, onTheSessionsScreen: Bool) {
        self.focus = onTheSessionsScreen && focus
        mixer = onTheSessionsScreen && mixerKeptOpen
    }

    /// None: no session, or neither choice on.
    public static let none = SessionRoom(
        focus: false, mixerKeptOpen: false, onTheSessionsScreen: false)

    /// Whether either reason holds.
    var isNeeded: Bool { focus || mixer }

    /// Whether a reason holds that didn't in `earlier`.
    func addsAReason(to earlier: Self) -> Bool {
        (focus && !earlier.focus) || (mixer && !earlier.mixer)
    }

    /// The least width the window keeps while the mixer is kept open on
    /// the session's screen: `beside`, the steps, the player at its floor
    /// and the mixer as the room counts it (``RoomCount``), and
    /// `sidebar`, the sidebar's width as counted while it shows (nil
    /// while it's put away), never past the screen the window is on,
    /// `space`, so the window stays on it. Nil full screen, where the Mac
    /// sizes the window and the player takes what's left, and nil without
    /// the mixer, the window's own minimum holding. The step doesn't
    /// count, so the window grows once, as the person opens the mixer,
    /// and holds still from a step with a song to one without.
    public func leastWindowWidth(
        beside: Double, sidebar: Double?, in space: WindowSpace?
    )
        -> Double?
    {
        guard mixer else { return nil }
        let wanted = beside + (sidebar ?? 0)
        switch space {
        case .screen(let width): return min(wanted, width)
        case .fullScreen: return nil
        case nil: return wanted
        }
    }

    /// Of a window `width` wide growing to `least`, the part on its left:
    /// a sidebar coming in where the window had no room for one beside
    /// `beside`, less than `sidebarLeast`, the narrowest a sidebar shows,
    /// grows it left, so nothing in it moves. The mixer opening beside a
    /// sidebar already shown grows it right, as windows grow.
    public static func leftGrowth(
        from width: Double, to least: Double, beside: Double, sidebarLeast: Double
    ) -> Double {
        guard width - beside < sidebarLeast else { return 0 }
        return max(0, least - max(width, beside))
    }

    /// The widest a column beside the session's player goes, the sidebar
    /// on its left or the mixer on its right, in a window `window` wide,
    /// the other column at `other` (0 while it's away): what leaves
    /// `fixed`, the steps, their divider and the player at its floor,
    /// their room. So a divider dragged stops at the player's floor, as a
    /// divider whose drag can't resize the window does on a Mac, and the
    /// window holds still. Never under the column's own least, `least`,
    /// where the window is too narrow for the floor, nor past its own
    /// widest, `most`.
    public static func widestColumn(
        inWindow window: Double, fixed: Double, other: Double, least: Double,
        most: Double? = nil
    ) -> Double {
        let room = max(window - fixed - other, least)
        return most.map { min(room, $0) } ?? room
    }

    /// Where a window spanning `window`, left edge to right, holds still
    /// as it grows to `width` to stay on its screen, spanning `screen`: a
    /// share of its width from its left edge. It grows left by `leading`,
    /// a column coming in on the left, so nothing in it moves, and right
    /// by the rest, as windows do; then moves only as far as it must to
    /// stay on its screen, left past its right edge, right past its left.
    /// Nil when it isn't growing, the Mac's own anchor holding.
    public static func anchorToGrow(
        _ window: ClosedRange<Double>, to width: Double, leading: Double = 0,
        within screen: ClosedRange<Double>
    ) -> Double? {
        let growth = width - (window.upperBound - window.lowerBound)
        guard growth > 0 else { return nil }
        var left = min(max(leading, 0), growth)
        let pastTheRight = window.upperBound + growth - left - screen.upperBound
        if pastTheRight > 0 { left += pastTheRight }
        let pastTheLeft = screen.lowerBound - (window.lowerBound - left)
        if pastTheLeft > 0 { left -= pastTheLeft }
        return min(max(left / growth, 0), 1)
    }
}

/// What the session's room grew a window by, to give back as the mixer
/// closes: the window's span, left edge to right, before the room first
/// asked it to grow, and the span it took at the width last asked. What
/// the window did, never what the room asked: two asks in one update
/// grow it once, and a window tiled or zoomed to another width isn't the
/// room's doing.
public struct RoomGrown: Equatable, Sendable {
    private let before: ClosedRange<Double>
    private var asked: Double
    private var grown: ClosedRange<Double>?

    /// A window spanning `before` as the room first asks it for `least`.
    public init(before: ClosedRange<Double>, asked least: Double) {
        self.before = before
        asked = least
    }

    /// The room asks the window for `least` again, as it changes.
    public mutating func ask(_ least: Double) {
        asked = least
    }

    /// The window came to span `span`: the room's growth when it's the
    /// width last asked.
    public mutating func took(_ span: ClosedRange<Double>) {
        guard abs(Self.width(span) - asked) < 0.5 else { return }
        grown = span
    }

    /// Where a window spanning `now` goes back to: its width before, each
    /// side in by what it grew there, wherever it moved since. Nil where
    /// the room never grew it, or the person resized it since.
    public func givenBack(from now: ClosedRange<Double>) -> ClosedRange<Double>? {
        guard let grown, Self.width(grown) > Self.width(before) + 0.5,
            abs(Self.width(now) - Self.width(grown)) < 0.5
        else { return nil }
        let left = before.lowerBound - grown.lowerBound
        let right = grown.upperBound - before.upperBound
        return (now.lowerBound + left)...(now.upperBound - right)
    }

    private static func width(_ span: ClosedRange<Double>) -> Double {
        span.upperBound - span.lowerBound
    }
}

/// The widths the session's room counts for the two columns beside the
/// steps and the player, the sidebar and the mixer: each as laid out as
/// the room or the window's columns change, never as it's dragged, so a
/// divider dragged never resizes the window. Driven by events, never
/// refusing: the room changing (``roomChanged(from:to:laidOut:)``) and
/// the window's columns changing
/// (``columnsChanged(from:to:in:laidOut:)``).
public struct RoomCount: Equatable, Sendable {
    /// A width for the sidebar and one for the mixer.
    public struct Widths: Equatable, Sendable {
        /// The sidebar's width.
        public let sidebar: Double
        /// The mixer's width.
        public let mixer: Double

        /// The sidebar `sidebar` wide and the mixer `mixer` wide.
        public init(sidebar: Double, mixer: Double) {
            self.sidebar = sidebar
            self.mixer = mixer
        }
    }

    /// The widths as counted.
    public let counted: Widths

    /// Counting `widths`, the columns' own before either is laid out.
    public init(_ widths: Widths) {
        counted = widths
    }

    /// The room went from `earlier` to `now`, the columns laid out at
    /// `laidOut`: the sidebar counts as laid out. The mixer closing counts
    /// at the width it had open, which it opens at again; as it opens it
    /// keeps that count, as its column reads narrower as it closes.
    public func roomChanged(
        from earlier: SessionRoom, to now: SessionRoom, laidOut: Widths
    ) -> Self {
        let closing = earlier.mixer && !now.mixer
        return Self(.init(sidebar: laidOut.sidebar, mixer: closing ? laidOut.mixer : counted.mixer))
    }

    /// The window's columns went from `earlier` to `now` in `room`, laid
    /// out at `laidOut`: the sidebar counts as laid out, and coming in
    /// beside the mixer kept open, the mixer too, as the two now share
    /// the window.
    public func columnsChanged<Columns: SidebarColumns>(
        from earlier: Columns, to now: Columns, in room: SessionRoom, laidOut: Widths
    ) -> Self {
        let besideTheMixer = room.mixer && earlier == .sidebarAway && now != .sidebarAway
        return Self(
            .init(sidebar: laidOut.sidebar, mixer: besideTheMixer ? laidOut.mixer : counted.mixer))
    }
}

/// A window's split-view columns, as the app's view names them: one value
/// for the columns with the sidebar put away.
public protocol SidebarColumns: Equatable {
    /// The columns with the sidebar put away.
    static var sidebarAway: Self { get }
}

/// Whose a window's sidebar is: the person's, or the session's while it
/// has the sidebar away, keeping the person's columns to give back.
/// Driven by events, never refusing: the room the session needs changing
/// (``roomChanged(from:to:shown:)``), and the window's columns changing
/// (``columnsChanged(to:)``).
public enum SidebarHold<Columns: SidebarColumns>: Equatable {
    /// The person's, shown or hidden as they leave it.
    case persons
    /// Put away for the session, the person's columns kept to give back.
    case putAway(restoring: Columns)

    /// The room the session needs went from `earlier` to `now`, the
    /// window's columns `shown`: the hold, and the columns to show. A
    /// reason turning on puts the sidebar away, even beside one already
    /// on, keeping what the person had to give back; both off gives it
    /// back. A reason turning off while the other holds changes nothing.
    public func roomChanged(
        from earlier: SessionRoom, to now: SessionRoom, shown: Columns
    ) -> (hold: Self, columns: Columns) {
        if now.addsAReason(to: earlier) {
            switch self {
            case .persons: return (.putAway(restoring: shown), .sidebarAway)
            case .putAway: return (self, .sidebarAway)
            }
        }
        guard earlier.isNeeded, !now.isNeeded, case .putAway(let own) = self else {
            return (self, shown)
        }
        return (.persons, own)
    }

    /// The window's columns changed to `shown`: once the person shows the
    /// sidebar the session put away, it is theirs again, kept as the
    /// session lets it go, until a reason turns on again.
    public func columnsChanged(to shown: Columns) -> Self {
        if case .putAway = self, shown != .sidebarAway { .persons } else { self }
    }
}

extension SidebarHold: Sendable where Columns: Sendable {}

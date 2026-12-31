import Practice
import Testing

/// The window's sidebar, put away while the session needs the room for
/// the person's own choices on its screen, and given back as the person
/// left it.
struct SidebarHoldTests {
    /// A split view's columns, as the app's view has them.
    enum Columns: SidebarColumns {
        case all, detailOnly
        static let sidebarAway = Self.detailOnly
    }

    /// The room for Focus, `focus`, and the mixer kept open, `mixer`, on
    /// the session's screen unless `elsewhere`.
    private static func room(
        focus: Bool = false, mixer: Bool = false, elsewhere: Bool = false
    ) -> SessionRoom {
        SessionRoom(focus: focus, mixerKeptOpen: mixer, onTheSessionsScreen: !elsewhere)
    }

    @Test(arguments: [Columns.all, .detailOnly])
    func theMixerKeptOpenPutsTheSidebarAwayAndGivesItBackAsLeft(_ own: Columns) {
        // Arrange
        let open = Self.room(mixer: true)

        // Act
        let putAway = SidebarHold<Columns>.persons.roomChanged(from: .none, to: open, shown: own)
        let givenBack = putAway.hold.roomChanged(
            from: open, to: Self.room(), shown: putAway.columns)

        // Assert
        #expect(putAway.columns == .detailOnly)
        #expect(givenBack.columns == own)
        #expect(givenBack.hold == .persons)
    }

    @Test(arguments: [true, false])
    func eitherReasonTurningOnPutsAwayTheSidebarShownBesideTheOther(focusFirst: Bool) {
        // Arrange: put away for one reason, the person showing the sidebar
        // again meanwhile
        let first = Self.room(focus: focusFirst, mixer: !focusFirst)
        let both = Self.room(focus: true, mixer: true)
        let putAway = SidebarHold<Columns>.persons.roomChanged(
            from: .none, to: first, shown: .all)
        let shownAgain = putAway.hold.columnsChanged(to: .all)

        // Act: the other reason turns on, then neither holds
        let second = shownAgain.roomChanged(from: first, to: both, shown: .all)
        let givenBack = second.hold.roomChanged(from: both, to: .none, shown: second.columns)

        // Assert: away again, then back as the person showed it
        #expect(second.columns == .detailOnly)
        #expect(givenBack.columns == .all)
    }

    @Test func leavingTheSessionsScreenGivesTheSidebarBackAndComingBackPutsItAway() {
        // Arrange: put away on the session's screen, the mixer kept open
        let onToday = Self.room(mixer: true)
        let putAway = SidebarHold<Columns>.persons.roomChanged(
            from: .none, to: onToday, shown: .all)

        // Act: to the song's page, the mixer still kept open, and back
        let elsewhere = Self.room(mixer: true, elsewhere: true)
        let left = putAway.hold.roomChanged(from: onToday, to: elsewhere, shown: putAway.columns)
        let back = left.hold.roomChanged(from: elsewhere, to: onToday, shown: left.columns)

        // Assert
        #expect(left.columns == .all)
        #expect(back.columns == .detailOnly)
    }

    @Test func aStepWithNoSongLeavesTheSidebarAwayWhileTheMixerIsKeptOpen() {
        // Arrange: put away on a song's step, the mixer kept open
        let songStep = Self.room(mixer: true)
        let putAway = SidebarHold<Columns>.persons.roomChanged(
            from: .none, to: songStep, shown: .all)

        // Act: on to a step that plays no song, whose player shows no
        // mixer; the room reads the person's choices, the same there
        let noSongStep = Self.room(mixer: true)
        let next = putAway.hold.roomChanged(
            from: songStep, to: noSongStep, shown: putAway.columns)

        // Assert
        #expect(next.columns == .detailOnly)
        #expect(next.hold == putAway.hold)
    }

    @Test func aReasonTurningOffBesideTheOtherLeavesTheSidebarAway() {
        // Arrange: put away in Focus with the mixer kept open
        let both = Self.room(focus: true, mixer: true)
        let putAway = SidebarHold<Columns>.persons.roomChanged(from: .none, to: both, shown: .all)

        // Act: Focus off
        let mixerOnly = Self.room(mixer: true)
        let after = putAway.hold.roomChanged(from: both, to: mixerOnly, shown: putAway.columns)

        // Assert
        #expect(after.columns == .detailOnly)
    }

    @Test(arguments: [Columns.all, .detailOnly])
    func theSidebarThePersonShowsMeanwhileIsTheirsAsTheSessionLetsItGo(_ chosen: Columns) {
        // Arrange: put away for the mixer kept open, from the sidebar the
        // person had hidden
        let open = Self.room(mixer: true)
        let putAway = SidebarHold<Columns>.persons.roomChanged(
            from: .none, to: open, shown: .detailOnly)

        // Act: shown by the person, then left shown or hidden again, and
        // the mixer closed
        let shown = putAway.hold.columnsChanged(to: .all).columnsChanged(to: chosen)
        let closed = shown.roomChanged(from: open, to: Self.room(), shown: chosen)

        // Assert
        #expect(closed.columns == chosen)
        #expect(closed.hold == .persons)
    }
}

/// The window's least width for the session's room: the mixer's room
/// while the person keeps it open, with the sidebar's while it shows,
/// never past the screen.
extension SidebarHoldTests {
    /// The steps, the player at its floor and the mixer as it opens.
    private static let besideTheMixer = 841.0
    /// The sidebar at its usual width.
    private static let sidebar = 240.0

    @Test func theMixerKeptOpenKeepsItsRoomWhicheverStepShows() {
        // Arrange: a song's step and one without a song, the mixer kept
        // open on both; the room reads the person's choice alone
        let onEitherStep = Self.room(mixer: true)

        // Act
        let least = onEitherStep.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: nil, in: .screen(width: 1512))

        // Assert
        #expect(least == Self.besideTheMixer)
    }

    @Test func aSidebarShownBesideTheMixerAddsItsWidth() {
        // Arrange
        let open = Self.room(mixer: true)

        // Act
        let least = open.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: Self.sidebar, in: .screen(width: 1512))

        // Assert
        #expect(least == Self.besideTheMixer + Self.sidebar)
    }

    @Test(arguments: [(nil, 841.0), (240.0, 1024.0)] as [(Double?, Double)])
    func theWindowNeverOutgrowsItsScreen(sidebar: Double?, least expected: Double) {
        // Arrange: CI's 1024-point display
        let open = Self.room(mixer: true)

        // Act
        let least = open.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: sidebar, in: .screen(width: 1024))

        // Assert
        #expect(least == expected)
    }

    /// Full screen, or a tile of full-screen Split View, the Mac sizes the
    /// window: the room asks nothing of it, and the player takes what's
    /// left, as on a small screen.
    @Test(arguments: [nil, 240.0])
    func aFullScreenWindowIsSizedByTheMac(sidebar: Double?) {
        // Arrange
        let open = Self.room(mixer: true)

        // Act
        let least = open.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: sidebar, in: .fullScreen)

        // Assert
        #expect(least == nil)
    }

    @Test func aWindowNotYetOnAScreenKeepsTheWholeRoom() {
        // Arrange
        let open = Self.room(mixer: true)

        // Act
        let least = open.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: Self.sidebar, in: nil)

        // Assert
        #expect(least == Self.besideTheMixer + Self.sidebar)
    }

    @Test(arguments: [
        SessionRoom(focus: true, mixerKeptOpen: false, onTheSessionsScreen: true),
        SessionRoom(focus: false, mixerKeptOpen: true, onTheSessionsScreen: false),
        .none,
    ])
    func withoutTheMixerKeptOpenOnItsScreenTheWindowKeepsItsOwnMinimum(_ room: SessionRoom) {
        // Act
        let least = room.leastWindowWidth(
            beside: Self.besideTheMixer, sidebar: Self.sidebar, in: .screen(width: 1512))

        // Assert
        #expect(least == nil)
    }
}

/// Where the window grows from as the session's room widens it: from its
/// left edge where that keeps it on its screen, else moving left only as
/// far as it must.
extension SidebarHoldTests {
    /// The screen this Mac shows, and a second one, CI's 1024 points, to
    /// its right.
    private static let screen = 0.0...1512
    private static let secondScreen = 1512.0...2536

    @Test(arguments: [
        // In the screen's middle, it grows right, as windows do.
        (300.0...1060, screen, 300.0),
        // Against the screen's right edge, it grows left.
        (752.0...1512, screen, 671.0),
        // Near it, it grows right as far as the edge, then left.
        (700.0...1460, screen, 671.0),
        // On the second screen, against its right edge too.
        (1776.0...2536, secondScreen, 1695.0),
    ])
    func theWindowGrowsFromWhereItStaysOnItsScreen(
        window: ClosedRange<Double>, screen: ClosedRange<Double>, left expected: Double
    ) throws {
        // Arrange: the window at its least, 760, grows to the mixer's 841
        let width = 841.0
        let growth = width - (window.upperBound - window.lowerBound)

        // Act
        let anchor = try #require(SessionRoom.anchorToGrow(window, to: width, within: screen))

        // Assert: grown about the anchor, its left edge where expected
        #expect((0...1).contains(anchor))
        #expect(window.lowerBound - anchor * growth == expected)
    }

    @Test(arguments: [760.0, 700])
    func aWindowNotGrowingLeavesTheAnchorToTheMac(width: Double) {
        // Act
        let anchor = SessionRoom.anchorToGrow(752.0...1512, to: width, within: Self.screen)

        // Assert
        #expect(anchor == nil)
    }
}

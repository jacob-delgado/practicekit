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
/// far as it must; and a column coming in on the left grows it left.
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

    /// A column coming in on the left, the sidebar beside the mixer,
    /// grows the window left by its width, so nothing in it moves, and
    /// right only as far as the screen's left edge needs.
    @Test(arguments: [
        // In the screen's middle, it grows left.
        (400.0...1241, screen, 160.0),
        // Near the screen's left edge, left as far as the edge, then right.
        (100.0...941, screen, 0.0),
        // Against it, it grows right.
        (0.0...841, screen, 0.0),
        // On the second screen, near its left edge too.
        (1600.0...2441, secondScreen, 1512.0),
    ])
    func aColumnComingInOnTheLeftGrowsTheWindowLeft(
        window: ClosedRange<Double>, screen: ClosedRange<Double>, left expected: Double
    ) throws {
        // Arrange: the window at the mixer's 841 grows by the sidebar's 240
        let width = 1081.0
        let growth = width - (window.upperBound - window.lowerBound)

        // Act
        let anchor = try #require(
            SessionRoom.anchorToGrow(window, to: width, leading: 240, within: screen))

        // Assert
        #expect((0...1).contains(anchor))
        #expect(window.lowerBound - anchor * growth == expected)
    }

    /// Of a growth, only the column on the left grows the window left:
    /// the rest, the mixer's, grows it right.
    @Test func onlyTheLeftColumnsPartOfAGrowthGoesLeft() throws {
        // Arrange: from 760 to 1081, 240 of it the sidebar's
        let window = 300.0...1060

        // Act
        let anchor = try #require(
            SessionRoom.anchorToGrow(window, to: 1081, leading: 240, within: Self.screen))

        // Assert: its left edge 240 further left, its right 81 further right
        #expect(window.lowerBound - anchor * 321 == 60)
    }

    /// A window growing `from` wide `to` the room, and the part of it on
    /// its left.
    struct Growth: Sendable, CustomTestStringConvertible {
        let from: Double
        let to: Double
        let left: Double
        let why: String
        var testDescription: String { why }
    }

    private static let growths: [Growth] = [
        Growth(from: 841, to: 1081, left: 240, why: "the sidebar shown beside the mixer"),
        Growth(from: 841, to: 1024, left: 183, why: "the sidebar shown, on CI's screen"),
        Growth(from: 900, to: 1081, left: 181, why: "the sidebar shown, with some room"),
        Growth(from: 760, to: 1081, left: 240, why: "the mixer and the sidebar at once"),
        Growth(from: 760, to: 841, left: 0, why: "the mixer opened, the sidebar away"),
        Growth(from: 1081, to: 1131, left: 0, why: "the mixer opened wider than it was"),
    ]

    /// Only a sidebar coming in where the window had no room for one
    /// grows it left; the mixer, opened beside a sidebar shown, grows it
    /// right.
    @Test(arguments: growths)
    func onlyASidebarComingInGrowsTheWindowLeft(_ growth: Growth) {
        // Act
        let left = SessionRoom.leftGrowth(
            from: growth.from, to: growth.to, beside: Self.besideTheMixer, sidebarLeast: 200)

        // Assert
        #expect(left == growth.left)
    }

    /// A column beside the session's player dragged wider in a window
    /// `window` wide, the other column at `other`, and the widest it
    /// goes.
    struct Drag: Sendable, CustomTestStringConvertible {
        let window: Double
        let other: Double
        let least: Double
        let most: Double?
        let widest: Double
        let why: String
        var testDescription: String { why }
    }

    /// The steps, their divider and the player at its floor.
    private static let besideTheColumns = 541.0

    private static let drags: [Drag] = [
        Drag(
            window: 1081, other: 300, least: 200, most: nil, widest: 240,
            why: "the sidebar, in the room made for it, stops where it is"),
        Drag(
            window: 1200, other: 300, least: 200, most: nil, widest: 359,
            why: "the sidebar, in a wider window, stops at the player's floor"),
        Drag(
            window: 760, other: 0, least: 200, most: nil, widest: 219,
            why: "the sidebar, without the mixer, in the smallest window"),
        Drag(
            window: 1024, other: 300, least: 200, most: nil, widest: 200,
            why: "the sidebar keeps its own least where the floor can't hold"),
        Drag(
            window: 841, other: 0, least: 260, most: 360, widest: 300,
            why: "the mixer, in the room made for it, stops where it is"),
        Drag(
            window: 1400, other: 240, least: 260, most: 360, widest: 360,
            why: "the mixer, with room to spare, stops at its own widest"),
        Drag(
            window: 1024, other: 240, least: 260, most: 360, widest: 260,
            why: "the mixer keeps its own least where the floor can't hold"),
    ]

    /// A divider dragged stops at the player's floor, never resizing the
    /// window, within the column's own least and widest.
    @Test(arguments: drags)
    func aColumnDraggedWiderStopsAtThePlayersFloor(_ drag: Drag) {
        // Act
        let widest = SessionRoom.widestColumn(
            inWindow: drag.window, beside: Self.besideTheColumns, other: drag.other,
            least: drag.least, most: drag.most)

        // Assert
        #expect(widest == drag.widest)
    }

    @Test(arguments: [760.0, 700])
    func aWindowNotGrowingLeavesTheAnchorToTheMac(width: Double) {
        // Act
        let anchor = SessionRoom.anchorToGrow(752.0...1512, to: width, within: Self.screen)

        // Assert
        #expect(anchor == nil)
    }
}

/// What the session's room grew a window by, given back as the mixer
/// closes: what the window did, read off its frame, never what the room
/// asked of it.
struct RoomGrownTests {
    /// Two asks in one update, the sidebar's room then none as it goes
    /// away, grow the window once: it gives back what it grew, right.
    @Test func aWindowGivesBackWhatItGrewNotWhatWasFirstAsked() {
        // Arrange
        var grown = RoomGrown(before: 100...860, asked: 1141)
        grown.ask(901)
        grown.took(100...1001)

        // Act
        let back = grown.givenBack(from: 100...1001)

        // Assert
        #expect(back == 100...860)
    }

    /// At the screen's trailing edge the window grew left: it goes back
    /// right by that, no more, staying on its screen.
    @Test func aWindowGrownLeftAtTheScreensEdgeGoesBackRightByAsMuch() {
        // Arrange
        var grown = RoomGrown(before: 740...1500, asked: 901)
        grown.took(599...1500)

        // Act
        let back = grown.givenBack(from: 599...1500)

        // Assert
        #expect(back == 740...1500)
    }

    @Test func aWindowMovedSinceGivesBackWhereItIsNow() {
        // Arrange: it grew 60 left and 81 right, then moved 200 right
        var grown = RoomGrown(before: 100...860, asked: 901)
        grown.took(40...941)

        // Act
        let back = grown.givenBack(from: 240...1141)

        // Assert
        #expect(back == 300...1060)
    }

    /// The room grows a window to the least it asks; a window tiled or
    /// zoomed to another width meanwhile isn't its doing, and a window
    /// resized since is the person's.
    @Test(arguments: [
        (took: [ClosedRange<Double>](), now: 100.0...860.0),
        (took: [100...1001, 0...1400], now: 0...1400),
        (took: [100...1001], now: 100...1100),
    ])
    func aWindowTheRoomDidntGrowKeepsItsWidth(took: [ClosedRange<Double>], now: ClosedRange<Double>)
    {
        // Arrange
        var grown = RoomGrown(before: 100...860, asked: 901)
        for span in took { grown.took(span) }

        // Act
        let back = grown.givenBack(from: now)

        // Assert
        #expect(back == nil)
    }
}

/// The widths the session's room counts for the sidebar and the mixer:
/// each as laid out as the room or the window's columns change, never as
/// it's dragged, so a divider dragged never resizes the window.
struct RoomCountTests {
    typealias Columns = SidebarHoldTests.Columns

    /// What changed: the room, or the window's columns in a room.
    enum Change: Sendable {
        case room(from: SessionRoom, to: SessionRoom)
        case columns(from: Columns, to: Columns, in: SessionRoom)
    }

    /// A change, and the widths counted after it, from the sidebar at
    /// 240 and the mixer at 300, the columns laid out at 219 and 280.
    struct Count: Sendable, CustomTestStringConvertible {
        let change: Change
        let sidebar: Double
        let mixer: Double
        let why: String
        var testDescription: String { why }
    }

    private static let mixer = SessionRoom(
        focus: false, mixerKeptOpen: true, onTheSessionsScreen: true)
    private static let focusAndMixer = SessionRoom(
        focus: true, mixerKeptOpen: true, onTheSessionsScreen: true)
    private static let elsewhere = SessionRoom(
        focus: false, mixerKeptOpen: true, onTheSessionsScreen: false)

    private static let counts: [Count] = [
        Count(
            change: .room(from: .none, to: mixer), sidebar: 219, mixer: 300,
            why: "the mixer opening keeps the width it closed at"),
        Count(
            change: .room(from: mixer, to: .none), sidebar: 219, mixer: 280,
            why: "the mixer closing counts the width it had open"),
        Count(
            change: .room(from: mixer, to: elsewhere), sidebar: 219, mixer: 280,
            why: "leaving the session's screen counts the mixer as it closes"),
        Count(
            change: .room(from: mixer, to: focusAndMixer), sidebar: 219, mixer: 300,
            why: "Focus turning on leaves the mixer as counted"),
        Count(
            change: .columns(from: .detailOnly, to: .all, in: mixer), sidebar: 219, mixer: 280,
            why: "the sidebar coming in beside the mixer counts both"),
        Count(
            change: .columns(from: .detailOnly, to: .all, in: .none), sidebar: 219, mixer: 300,
            why: "the sidebar coming in without the mixer counts only it"),
        Count(
            change: .columns(from: .all, to: .detailOnly, in: mixer), sidebar: 219, mixer: 300,
            why: "the sidebar going away leaves the mixer as counted"),
    ]

    @Test(arguments: counts)
    func eachChangeCountsTheColumnsItConcerns(_ count: Count) {
        // Arrange
        let before = RoomCount(.init(sidebar: 240, mixer: 300))
        let laidOut = RoomCount.Widths(sidebar: 219, mixer: 280)

        // Act
        let after =
            switch count.change {
            case .room(let earlier, let now):
                before.roomChanged(from: earlier, to: now, laidOut: laidOut)
            case .columns(let earlier, let now, let room):
                before.columnsChanged(from: earlier, to: now, in: room, laidOut: laidOut)
            }

        // Assert
        #expect(after.counted == RoomCount.Widths(sidebar: count.sidebar, mixer: count.mixer))
    }

    /// The mixer dragged narrower, closed and opened again: it counts at
    /// the width it closed at, as it opens there, never at the narrower
    /// width its column reads as it closes.
    @Test func theMixerOpensAgainCountedAtTheWidthItClosedAt() {
        // Arrange: opened at 300, then dragged to 280
        let opened = RoomCount(.init(sidebar: 219, mixer: 300))
            .roomChanged(from: .none, to: Self.mixer, laidOut: .init(sidebar: 219, mixer: 300))

        // Act: closed at 280, its column read at 260 as it closed; opened
        let closed = opened.roomChanged(
            from: Self.mixer, to: .none, laidOut: .init(sidebar: 219, mixer: 280))
        let openedAgain = closed.roomChanged(
            from: .none, to: Self.mixer, laidOut: .init(sidebar: 219, mixer: 260))

        // Assert
        #expect(openedAgain.counted.mixer == 280)
    }

    /// A column dragged between changes is counted by neither a drag nor
    /// a change that doesn't concern it: the mixer dragged wider, then
    /// Focus turning on, keeps the mixer as it opened.
    @Test func aDraggedMixerIsntCountedByAChangeThatDoesntConcernIt() {
        // Arrange: opened at 300, then dragged to 340
        let opened = RoomCount(.init(sidebar: 219, mixer: 300))
            .roomChanged(from: .none, to: Self.mixer, laidOut: .init(sidebar: 219, mixer: 300))

        // Act
        let focused = opened.roomChanged(
            from: Self.mixer, to: Self.focusAndMixer, laidOut: .init(sidebar: 219, mixer: 340))

        // Assert
        #expect(focused.counted.mixer == 300)
    }
}

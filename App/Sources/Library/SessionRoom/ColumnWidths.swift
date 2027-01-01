import Practice
import SwiftUI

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

    /// The sidebar's and the mixer's widths as laid out, for the room to
    /// count (``RoomCount``).
    var laidOut: RoomCount.Widths { .init(sidebar: sidebar, mixer: mixer) }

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

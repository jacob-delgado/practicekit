import XCTest

/// An element of a window as its placement reads it: what it is to where
/// things are drawn, its frame, and what it holds, told by `id`.
struct PlacedElement<ID: Hashable> {
    /// What an element is to where things are drawn.
    enum Role {
        /// A window or a scroll view: what it holds shows only inside it.
        case window, scrollView
        /// Drawn over the rest of its layer in its window: the bottom bar.
        case bar
        /// Drawn over everything: a popover, a menu.
        case popUp
        /// Drawn over its window's content, the bottom bar's too: a layer
        /// of its own.
        case sheet
        case content
    }

    let id: ID
    let role: Role
    let frame: CGRect
    var children: [PlacedElement] = []
}

extension PlacedElement where ID == XCUIApplication.Identity {
    /// The bottom bar, which a page's scroll view runs on under.
    private static var bar: String { "PlayerBar" }

    /// `element` as read, and all it holds.
    @MainActor
    init(_ element: any XCUIElementSnapshot) {
        let role: Role =
            switch element.elementType {
            case .window: .window
            case .scrollView: .scrollView
            case .sheet: .sheet
            case .popover, .menu: .popUp
            default: element.identifier == Self.bar ? .bar : .content
            }
        self.init(
            id: XCUIApplication.Identity(element), role: role, frame: element.frame,
            children: element.children.map(PlacedElement.init))
    }
}

/// Where the elements of windows are drawn: the part of the screen their
/// window and the scroll views around them show, the layer they are in
/// (the window's content, or a sheet over it), and the overlay each is
/// part of: the bottom bar, drawn over the rest of its layer, or a
/// popover or a menu, drawn over everything. Decided by frames alone.
enum Placement {
    /// Where one element is drawn.
    private struct Place<ID: Hashable> {
        /// Its window's place, front to back.
        let window: Int
        var shown = CGRect.infinite
        /// How many sheets it is in.
        var layer = 0
        /// The overlay it is part of.
        var overlay: ID?
    }

    /// An overlay, and where it is drawn.
    private struct Overlay<ID: Hashable> {
        let id: ID
        let isPopUp: Bool
        let frame: CGRect
        let window: Int
        let layer: Int

        /// Whether it is drawn over an element placed at `place` that
        /// isn't part of it: a pop-up over everything, the bottom bar over
        /// its window's layer and the layers under it, never a sheet over
        /// it. A window in front covers what's behind it whatever it holds.
        func isOver(_ place: Place<ID>) -> Bool {
            guard id != place.overlay else { return false }
            return isPopUp || (window == place.window && layer >= place.layer)
        }
    }

    /// The elements of `windows`, read front to back, that aren't drawn
    /// whole: cut off by what shows them, under an overlay drawn over them
    /// that they aren't part of, or under a window in front of theirs.
    static func undrawn<ID>(in windows: [PlacedElement<ID>]) -> Set<ID> {
        var placed: [(element: PlacedElement<ID>, place: Place<ID>)] = []
        var overlays: [Overlay<ID>] = []
        func place(_ element: PlacedElement<ID>, in parent: Place<ID>) {
            var here = parent
            switch element.role {
            case .window, .scrollView: here.shown = parent.shown.intersection(element.frame)
            case .sheet: here.layer += 1
            case .bar, .popUp:
                here.overlay = element.id
                overlays.append(
                    Overlay(
                        id: element.id, isPopUp: element.role == .popUp, frame: element.frame,
                        window: here.window, layer: here.layer))
            case .content: break
            }
            placed.append((element, here))
            element.children.forEach { place($0, in: here) }
        }
        for (index, window) in windows.enumerated() {
            place(window, in: Place(window: index))
        }
        let fronts = windows.map(\.frame)
        let undrawn = placed.filter { element, place in
            let frame = element.frame
            return !place.shown.contains(frame)
                || overlays.contains { $0.isOver(place) && covers($0.frame, frame) }
                || fronts.prefix(place.window).contains { covers($0, frame) }
        }
        return Set(undrawn.map(\.element.id))
    }

    /// Whether `over` covers any of `frame`.
    private static func covers(_ over: CGRect, _ frame: CGRect) -> Bool {
        let overlap = over.intersection(frame)
        return overlap.width > 0 && overlap.height > 0
    }
}

/// A window's title as AppKit draws it: a text of the window's own, outside
/// the app's views, in the title bar, level with the window's close,
/// minimize and zoom buttons. The app draws none of its own there: its
/// toolbar, below the title in Settings, is an element of its own.
enum WindowTitle {
    /// Whether a window's own element of `type`, framed `frame`, is its
    /// title, the window's close button framed `close`.
    static func isTitle(
        _ type: XCUIElement.ElementType, framed frame: CGRect, besideClose close: CGRect
    ) -> Bool {
        type == .staticText && frame.minY < close.maxY && frame.maxY > close.minY
    }
}

import XCTest

extension XCUIApplication {
    /// Where an element of a window is drawn: the part of the screen its
    /// window and the scroll views around it show, and the overlay drawn
    /// over the window (the bottom bar, a popover, a menu) it is part of.
    struct Placement {
        /// Its window's place, front to back.
        var window: Int
        var shown = CGRect.infinite
        var overlay: CGRect?

        /// The bottom bar, which a page's scroll view runs on under.
        private static let bar = "PlayerBar"

        /// The placement of `element`, a child of an element placed here.
        @MainActor
        func placing(_ element: any XCUIElementSnapshot) -> Placement {
            var placed = self
            switch element.elementType {
            case .window, .scrollView: placed.shown = shown.intersection(element.frame)
            case .popover, .menu: placed.overlay = element.frame
            default: if element.identifier == Self.bar { placed.overlay = element.frame }
            }
            return placed
        }

        /// The elements of `windows`, read front to back, that aren't
        /// drawn whole: cut off by what shows them, or under an overlay
        /// they aren't part of, or under a window in front of theirs.
        @MainActor
        static func undrawn(in windows: [any XCUIElementSnapshot]) -> Set<Identity> {
            var placed: [(element: any XCUIElementSnapshot, placement: Placement)] = []
            func place(_ element: any XCUIElementSnapshot, in parent: Placement) {
                let placement = parent.placing(element)
                placed.append((element, placement))
                element.children.forEach { place($0, in: placement) }
            }
            for (index, window) in windows.enumerated() {
                place(window, in: Placement(window: index))
            }
            let overlays = placed.compactMap(\.placement.overlay)
            let fronts = windows.map(\.frame)
            func covers(_ over: CGRect, _ frame: CGRect) -> Bool {
                let overlap = over.intersection(frame)
                return overlap.width > 0 && overlap.height > 0
            }
            let undrawn = placed.filter { element, placement in
                let frame = element.frame
                return !placement.shown.contains(frame)
                    || overlays.contains { $0 != placement.overlay && covers($0, frame) }
                    || fronts.prefix(placement.window).contains { covers($0, frame) }
            }
            return Set(undrawn.map { Identity($0.element) })
        }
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

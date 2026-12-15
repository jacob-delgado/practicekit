import XCTest

// Steps the import screen's UI tests share: its queue, and words read as
// a label or a value.

extension XCUIElement {
    /// The import queue, whose name goes on to say how many songs it holds.
    var importQueue: XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Import Queue'"))
            .firstMatch
    }

    /// Whether a person can reach the element as `window` opens: whole
    /// inside it, and hittable. `isHittable` alone says yes to an element
    /// a scroll view clips.
    func isInReach(in window: XCUIElement) -> Bool {
        window.frame.contains(frame) && isHittable
    }
}

extension NSPredicate {
    /// Words beginning `start`, as a label or a value: macOS 27.2.1 moves
    /// some labels to values.
    static func words(beginning start: String) -> NSPredicate {
        NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start)
    }

    /// Words holding `part`, as a label or a value.
    static func words(containing part: String) -> NSPredicate {
        NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", part, part)
    }
}

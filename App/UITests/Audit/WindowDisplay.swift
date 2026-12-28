import AppKit
import XCTest

extension XCUIApplication {
    /// The scale `picture` of the window was read at, checked against the
    /// display the window is on: a wrong reading judges contrast at the
    /// wrong scale, or not at all, as when a Retina screen read 1 and
    /// every audit passed unmeasured. A window on a 1x display beside a
    /// Retina one is read at 1x, and contrast isn't measured there.
    @MainActor
    func scale(of picture: WindowPicture) throws -> Double {
        let display = try display(holding: picture.window)
        guard picture.scale == display.scale else {
            throw AuditFailure.scaleMisread(read: picture.scale, display: display)
        }
        return picture.scale
    }

    /// The display the front window is on, as AppKit tells the test
    /// runner of its screens.
    @MainActor
    func displayOfFrontWindow() throws -> WindowDisplay {
        try display(holding: windows.firstMatch.frame)
    }

    /// The display AppKit gives `window`, a frame in XCTest's points.
    @MainActor
    private func display(holding window: CGRect) throws -> WindowDisplay {
        let displays = NSScreen.screens.map(WindowDisplay.init)
        guard let display = WindowDisplay.holding(window, among: displays) else {
            throw AuditFailure.noDisplay(window: window, displays: displays)
        }
        return display
    }
}

/// A display, as AppKit tells the test runner of it: its name and the
/// scale it draws at, 1 or 2.
struct WindowDisplay: CustomStringConvertible, Equatable {
    let name: String
    /// Where it is, in AppKit's points, which start at the main display's
    /// bottom left.
    let frame: CGRect
    let scale: Double

    init(name: String, frame: CGRect, scale: Double) {
        self.name = name
        self.frame = frame
        self.scale = scale
    }

    @MainActor
    init(_ screen: NSScreen) {
        self.init(
            name: screen.localizedName, frame: screen.frame,
            scale: Double(screen.backingScaleFactor))
    }

    var description: String { "\(name), which draws at \(scale)x" }

    /// The one of `displays`, the main display first, that holds most of
    /// `window`, a frame in XCTest's points, which start at the main
    /// display's top left: AppKit gives a window the screen it's most on.
    /// None when no display holds any of it.
    static func holding(_ window: CGRect, among displays: [WindowDisplay]) -> WindowDisplay? {
        let top = displays.first?.frame.maxY ?? 0
        let flipped = CGRect(
            x: window.minX, y: top - window.maxY, width: window.width, height: window.height)
        let area = { (display: WindowDisplay) in
            let overlap = display.frame.intersection(flipped)
            return overlap.isNull ? 0 : overlap.width * overlap.height
        }
        guard let most = displays.max(by: { area($0) < area($1) }), area(most) > 0 else {
            return nil
        }
        return most
    }
}

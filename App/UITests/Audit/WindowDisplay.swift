import AppKit
import XCTest

extension XCUIApplication {
    /// The scale `picture` of the window was read at, checked against the
    /// display the window is on: a wrong reading judges contrast at the
    /// wrong scale, or not at all, as when a Retina screen read 1 and
    /// every audit passed unmeasured. A window on a 1x display beside a
    /// Retina one is read at 1x, and contrast isn't measured there.
    @MainActor
    func scale(of picture: Data) throws -> Double {
        let read = pixelsPerPoint(in: picture)
        let display = try displayOfFrontWindow()
        guard read == display.scale else {
            throw AuditFailure.scaleMisread(read: read, display: display)
        }
        return read
    }

    /// The display the front window is on, as AppKit tells the test
    /// runner of its screens.
    @MainActor
    func displayOfFrontWindow() throws -> WindowDisplay {
        let window = windows.firstMatch.frame
        let displays = NSScreen.screens.map(WindowDisplay.init)
        guard let display = WindowDisplay.holding(window, among: displays) else {
            throw AuditFailure.noDisplay(window: window, displays: displays)
        }
        return display
    }

    /// Pixels per point where the window is drawn, 1 on CI's runner and 2
    /// on Retina: the pixels of `picture`, the window's, against the points
    /// of its frame. Not the size of the picture's image, which macOS 27.3
    /// gives in pixels too: that read 1 on Retina, and the filter dropped
    /// every contrast issue everywhere (found 2026-12-23).
    @MainActor
    private func pixelsPerPoint(in picture: Data) -> Double {
        let points = windows.firstMatch.frame.width
        guard let pixels = NSBitmapImageRep(data: picture)?.pixelsWide, points > 0 else {
            return 1
        }
        return (Double(pixels) / points).rounded()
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

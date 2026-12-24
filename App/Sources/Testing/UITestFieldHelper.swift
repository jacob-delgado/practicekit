#if DEBUG
    import AppKit

    /// A helper window over a field, under UI test, as the system shows
    /// one: from `PRACTICEKIT_UI_TEST_FIELD_HELPER=takes-key`, as a field
    /// begins typing, a small window hangs from the field's window and
    /// takes key, handing each key on to the field, as AutoFill's
    /// suggestions do, but Escape, which puts it away, as it puts them
    /// away. AutoFill shows only now and then, and not at all
    /// where the app asks it not to (`Info.plist`), so a test of what a
    /// field keeps while a helper has key (`GoalsUITests`) can't wait for
    /// it to show.
    @MainActor
    enum UITestFieldHelper {
        static let variable = "PRACTICEKIT_UI_TEST_FIELD_HELPER"
        private static var shown: Helper?
        private static var editing: [any NSObjectProtocol] = []

        /// Shows the helper over each field as it begins typing, until it
        /// stops, if the test asks.
        static func showIfAsked() {
            guard ProcessInfo.processInfo.environment[variable] == "takes-key" else { return }
            let center = NotificationCenter.default
            editing = [
                center.addObserver(
                    forName: NSText.didBeginEditingNotification, object: nil, queue: .main
                ) { note in
                    let editor = note.object as? NSView
                    MainActor.assumeIsolated { show(over: editor?.window) }
                },
                center.addObserver(
                    forName: NSText.didEndEditingNotification, object: nil, queue: .main
                ) { _ in
                    MainActor.assumeIsolated { hide() }
                },
            ]
        }

        private static func show(over window: NSWindow?) {
            guard let window, shown == nil else { return }
            let helper = Helper(over: window)
            window.addChildWindow(helper, ordered: .above)
            helper.makeKey()
            shown = helper
        }

        private static func hide() {
            guard let helper = shown else { return }
            shown = nil
            helper.parent?.removeChildWindow(helper)
            helper.orderOut(nil)
        }

        /// A small window that takes key, never main, and hands each key
        /// but Escape to what has the keyboard in the window it hangs from.
        private final class Helper: NSWindow {
            private static let escape: UInt16 = 53

            convenience init(over window: NSWindow) {
                let corner = window.frame.origin
                self.init(
                    contentRect: NSRect(x: corner.x + 20, y: corner.y + 20, width: 160, height: 32),
                    styleMask: .borderless, backing: .buffered, defer: false)
                title = "Suggestions"
            }

            override var canBecomeKey: Bool { true }

            override func keyDown(with event: NSEvent) {
                if event.keyCode == Self.escape {
                    hide()
                } else {
                    parent?.firstResponder?.keyDown(with: event)
                }
            }
        }
    }
#endif

#if DEBUG
    import AppKit
    import notify

    /// Under UI test, the app quits itself as a test ends: the runner posts
    /// ``UITestQuitSignal`` from its tearDown, a Darwin notification, which
    /// its sandbox lets it post and which reaches the app at once. XCTest
    /// otherwise ends the app as the next test launches it, which takes two
    /// seconds a test, where quitting takes a tenth of one. A test has the
    /// app send itself the quit event too, as loginwindow sends it at Log
    /// Out or Restart, which a test never tries for real.
    enum UITestQuit {
        /// Quits on the signal of the run that launched the app, and
        /// sends itself the quit event on its signals, from now on; not
        /// at all for an app launched without one.
        static func listen() {
            guard let token = ProcessInfo.processInfo.environment[UITestQuitSignal.variable] else {
                return
            }
            register(UITestQuitSignal.name(token: token)) { quit() }
            for reason in UITestQuitSignal.Reason.allCases {
                register(UITestQuitSignal.eventName(token: token, reason: reason)) {
                    // From the run loop, as the Dock's and loginwindow's
                    // reach the app, never inside a main-queue job.
                    RunLoop.main.perform { sendQuitEvent(for: reason) }
                }
            }
        }

        /// Does `action` on the main thread each time `name` is posted.
        private static func register(_ name: String, _ action: @escaping @MainActor () -> Void) {
            var registration: Int32 = 0
            let status = notify_register_dispatch(name, &registration, .main) { _ in
                MainActor.assumeIsolated { action() }
            }
            if status != NOTIFY_STATUS_OK {
                // The test then ends the app itself, or waits in vain, and
                // says so.
                NSLog("UI test: can't listen for %@ (notify status %u)", name, status)
            }
        }

        /// Sends the app the quit event, with its reason, as loginwindow
        /// sends it, not waiting for the answer.
        private static func sendQuitEvent(for reason: UITestQuitSignal.Reason) {
            let event = NSAppleEventDescriptor(
                eventClass: AEEventClass(kCoreEventClass), eventID: AEEventID(kAEQuitApplication),
                targetDescriptor: NSAppleEventDescriptor(processIdentifier: getpid()),
                returnID: AEReturnID(kAutoGenerateReturnID),
                transactionID: AETransactionID(kAnyTransactionID))
            let code =
                switch reason {
                case .logOut: OSType(kAELogOut)
                case .reallyLogOut: OSType(kAEReallyLogOut)
                }
            event.setParam(
                NSAppleEventDescriptor(enumCode: code), forKeyword: AEKeyword(kAEQuitReason))
            do {
                try event.sendEvent(options: [.noReply], timeout: 10)
            } catch {
                NSLog("UI test: the quit event wasn't sent: %@", "\(error)")
            }
        }

        /// Saves what quitting saves (``QuitSaves``), then exits without
        /// asking, as a test's end can come with a sheet or a session up:
        /// not `NSApp.terminate`, which a sheet or a modal holds up. Every
        /// observer of `willTerminateNotification` sees one, posted by
        /// hand.
        @MainActor
        private static func quit() {
            Task {
                QuitSaves.shared.saveWhatWaits()
                QuitSaves.shared.endWhatQuittingEnds()
                _ = await QuitSaves.shared.takesStillSaving()
                NotificationCenter.default.post(
                    name: NSApplication.willTerminateNotification, object: NSApp)
                exit(0)
            }
        }
    }
#endif

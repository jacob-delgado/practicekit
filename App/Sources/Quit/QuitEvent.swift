import AppKit
// The Apple Event Manager's suspend and resume, which keep a quit event
// unanswered while Quit waits, are declared only here.
import Carbon.HIToolbox
import CoreServices

/// The Dock's Quit, Log Out, Restart and a script's quit, which reach the
/// app as the quit Apple event, not as ⌘Q: AppKit refuses it under a
/// sheet without asking the app, or reaching `terminate(_:)`, so an
/// export's sheet would leave it refused unsaid. While a window shows an
/// export's sheet, it goes to Quit's own handling of the export
/// (``ExportSheetsAtQuit``), and, as AppKit's own does while it waits on
/// the app, it is answered only once Quit is decided; otherwise to
/// AppKit's own handler, as before.
@MainActor
enum QuitEvent {
    /// AppKit's handler of the quit event, as it was at launch, its
    /// reference by its address, which can cross to the handler.
    private static var appKits: (handler: AEEventHandlerUPP, refcon: UInt)?

    /// The quit events waiting, suspended, for Quit to be decided, each
    /// with its reply.
    private static var waiting: [(event: AppleEvent, reply: AppleEvent)] = []

    /// Takes the quit event from AppKit, handing it back whenever no
    /// export's sheet shows; once, as the app finishes launching.
    static func route() {
        var handler: AEEventHandlerUPP?
        var refcon: UnsafeMutableRawPointer?
        let found = AEGetEventHandler(
            AEEventClass(kCoreEventClass), AEEventID(kAEQuitApplication), &handler, &refcon,
            false)
        guard found == noErr, let handler else {
            return Mistake.report("AppKit's quit event handler wasn't found: \(found)")
        }
        appKits = (handler, UInt(bitPattern: refcon))
        let installed = AEInstallEventHandler(
            AEEventClass(kCoreEventClass), AEEventID(kAEQuitApplication), handleQuit, nil, false)
        if installed != noErr {
            Mistake.report("The quit event's handler wasn't installed: \(installed)")
        }
    }

    /// Answers each quit event waiting for Quit: that PracticeKit quits,
    /// or that the quit was cancelled, so a logout goes on, or stops
    /// there, at once.
    static func answerWaiting(quits: Bool) {
        let answered = waiting
        waiting = []
        for (event, reply) in answered {
            var event = event
            var reply = reply
            if !quits, reply.descriptorType != DescType(typeNull) {
                var cancelled = Int32(userCanceledErr)
                let put = AEPutParamPtr(
                    &reply, AEKeyword(keyErrorNumber), DescType(typeSInt32), &cancelled,
                    MemoryLayout<Int32>.size)
                if put != noErr { Mistake.report("A quit event's answer wasn't set: \(put)") }
            }
            // No handler: the event was handled; only its reply is sent.
            let resumed = AEResumeTheCurrentEvent(&event, &reply, nil, nil)
            if resumed != noErr { Mistake.report("A quit event wasn't answered: \(resumed)") }
        }
    }

    /// Hands the quit event to Quit's handling of the export while its
    /// sheet shows, the app brought forward to ask; to AppKit's handler
    /// otherwise.
    private static let handleQuit: AEEventHandlerUPP = { event, reply, _ in
        // Apple events are handled on the main thread, which holds the
        // event and its reply until the handler returns, or, suspended,
        // until they're answered there.
        nonisolated(unsafe) let event = event
        nonisolated(unsafe) let reply = reply
        return MainActor.assumeIsolated { handle(event, reply) }
    }

    private static func handle(
        _ event: UnsafePointer<AppleEvent>?, _ reply: UnsafeMutablePointer<AppleEvent>?
    ) -> OSErr {
        if QuitSaves.shared.exportSheets.contains(where: \.run.isOpen) {
            // The Dock's Quit or a logout comes with another app in front.
            NSApp.activate()
            switch ExportSheetsAtQuit.quit() {
            case .goesOn: break
            case .kept: return OSErr(userCanceledErr)
            case .waits: return suspend(event, reply)
            }
        }
        guard let appKits else { return OSErr(errAEEventNotHandled) }
        return appKits.handler(event, reply, UnsafeMutableRawPointer(bitPattern: appKits.refcon))
    }

    /// Keeps `event` waiting, unanswered, until Quit is decided
    /// (``answerWaiting(quits:)``).
    private static func suspend(
        _ event: UnsafePointer<AppleEvent>?, _ reply: UnsafeMutablePointer<AppleEvent>?
    ) -> OSErr {
        guard let event, let reply else { return OSErr(noErr) }
        let suspended = AESuspendTheCurrentEvent(event)
        guard suspended == noErr else {
            Mistake.report("A quit event couldn't wait for Quit: \(suspended)")
            return OSErr(noErr)
        }
        waiting.append((event.pointee, reply.pointee))
        return OSErr(noErr)
    }
}

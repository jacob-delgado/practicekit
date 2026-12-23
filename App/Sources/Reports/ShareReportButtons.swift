import AppKit
import SwiftUI

/// The share sheet's last row: Cancel, Share… and Save Report…, and
/// while a report is written, what is being written, its buttons dimmed.
struct ShareReportButtons: View {
    /// What the sheet writes meanwhile: nothing, or the report, to save
    /// or to share, its takes copied away from the main actor.
    enum Writing {
        case nothing
        case saving
        case sharing

        /// What the sheet says meanwhile, beside its buttons: short, to
        /// fit beside them on one line.
        var said: String? {
            switch self {
            case .nothing: nil
            case .saving: "Saving…"
            case .sharing: "Preparing…"
            }
        }

        /// What VoiceOver hears as it begins, which the dimmed buttons
        /// alone don't say.
        var announced: String? {
            switch self {
            case .nothing: nil
            case .saving: "Saving the report…"
            case .sharing: "Preparing the report to share…"
            }
        }
    }

    let writing: Writing
    /// Whether the days chosen hold anything to send.
    let hasSomethingToSend: Bool
    /// The view behind Share…, for the share menu to point at.
    @Binding var shareAnchor: NSView?
    let cancel: () -> Void
    let share: () -> Void
    let save: () -> Void

    var body: some View {
        HStack {
            if let said = writing.said {
                // The words beside it say what it shows.
                ProgressView().controlSize(.small).accessibilityHidden(true)
                Text(said)
            }
            Spacer()
            Button("Cancel", role: .cancel, action: cancel)
                .keyboardShortcut(.cancelAction)
                .disabled(writing != .nothing)
            // AirDrop sends the report's package as it is and Mail zips
            // it; services that can't take a folder aren't offered.
            Button("Share…", action: share)
                .background(ShareAnchor(view: $shareAnchor))
                .disabled(!canWrite)
            Button("Save Report…", action: save)
                .keyboardShortcut(.defaultAction)
                .disabled(!canWrite)
        }
        .onChange(of: writing) {
            if let announced = writing.announced {
                AccessibilityNotification.Announcement(announced).post()
            }
        }
    }

    /// Whether Share and Save can write a report: one with something in
    /// it, none being written.
    private var canWrite: Bool { hasSomethingToSend && writing == .nothing }
}

/// Hands back the AppKit view behind a SwiftUI control, so an AppKit
/// popover (the share picker) can point at it.
private struct ShareAnchor: NSViewRepresentable {
    @Binding var view: NSView?

    func makeNSView(context: Context) -> NSView {
        let anchor = NSView()
        // After this update: a binding set while SwiftUI makes the view
        // is dropped, with a runtime warning.
        DispatchQueue.main.async { view = anchor }
        return anchor
    }

    func updateNSView(_ nsView: NSView, context: Context) {}
}

#Preview("Ready to save or share") {
    ShareReportButtons(
        writing: .nothing, hasSomethingToSend: true, shareAnchor: .constant(nil)
    ) {
    } share: {
    } save: {
    }
    .frame(width: 400)
    .padding()
}

#Preview("Saving the report, its takes copied") {
    ShareReportButtons(
        writing: .saving, hasSomethingToSend: true, shareAnchor: .constant(nil)
    ) {
    } share: {
    } save: {
    }
    .frame(width: 400)
    .padding()
}

#Preview("Making the report to share") {
    ShareReportButtons(
        writing: .sharing, hasSomethingToSend: true, shareAnchor: .constant(nil)
    ) {
    } share: {
    } save: {
    }
    .frame(width: 400)
    .padding()
}

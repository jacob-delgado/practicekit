import AppKit
import Library
import SwiftUI

// The rig in the player bar (docs/design.md, *Bottom of every screen*):
// while it is on, its controls or a button that opens them, and in a
// session its level and that button at the bar's end; where it stopped
// by itself, Amp Stopped in their place.

/// The rig, while it is on and no session is: the guitar's level, which
/// rig (opening Play), Previous and Next, the tuner, and Stop. It keeps
/// sounding on every screen until stopped. Its controls are in the bar
/// only where they fit with its name whole; elsewhere a button opens
/// them in a popover, as the song's volume does.
struct RigOn: View {
    let rig: PlayModel
    let showPlay: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            RigControls(rig: rig, showPlay: showPlay)
                .fixedSize()
            RigButton(rig: rig, showPlay: showPlay)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rig")
    }
}

/// The rig, while it is on, in a session: a button that opens its
/// controls, with the guitar's level beside it if `showsLevel`, at the
/// bar's end in one form on every step, so stepping never moves it or
/// changes it under the pointer.
struct RigInASession: View {
    let rig: PlayModel
    let player: PlayerModel?
    let showsLevel: Bool
    let showPlay: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            if showsLevel { RigLevel(rig: rig) }
            RigButton(rig: rig, showPlay: showPlay)
        }
        .fixedSize()
        // At the bar's end, so the caption ends there too, not past it,
        // and runs whole over the session's buttons beside the rig.
        .overlay(alignment: .topTrailing) { UpcomingRig(rig: rig, player: player).fixedSize() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rig")
    }
}

/// The rig stopped by itself, as the sound devices changed or the
/// guitar's sound stopped, and its controls went from the bar with it,
/// while no session is: kept said, on every screen, where Play's note is
/// out of sight. "Amp Stopped" behind a yellow warning sign where it fits
/// whole, else the sign alone, as the rig's own controls give way.
struct AmpStopped: View {
    let rig: PlayModel
    let problem: InputProblem
    let showPlay: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            AmpStoppedButton(rig: rig, problem: problem, showPlay: showPlay)
                .fixedSize()
            AmpStoppedButton(rig: rig, problem: problem, showPlay: showPlay)
                .labelStyle(.iconOnly)
        }
    }
}

/// The rig stopped by itself, in a session: the warning sign alone, at
/// the bar's end where the rig's button was, one form on every step as
/// that button is.
struct AmpStoppedInASession: View {
    let rig: PlayModel
    let problem: InputProblem
    let showPlay: () -> Void

    var body: some View {
        AmpStoppedButton(rig: rig, problem: problem, showPlay: showPlay)
            .labelStyle(.iconOnly)
            .fixedSize()
    }
}

/// Amp Stopped, which opens Play, whose note says why and turns it on
/// again, and on Play brings the note back into sight, VoiceOver's focus
/// on it; its help tag says why too.
private struct AmpStoppedButton: View {
    let rig: PlayModel
    let problem: InputProblem
    let showPlay: () -> Void

    var body: some View {
        Button {
            rig.askWhy()
            showPlay()
        } label: {
            Label {
                Text(title)
            } icon: {
                sign
            }
            .lineLimit(1)
        }
        .help("\(problem.sentence(turnOn: rig.turnOn(by: rig.toggleTitle))) Show Play.")
        // Named with its sign alone too.
        .accessibilityLabel(title)
    }

    private var title: String { "\(rig.switchName) Stopped" }

    /// The warning sign, its mark black on the yellow: in a session the
    /// sign alone says the amp stopped, and the yellow alone measured
    /// 1.3:1 on the bar's button in the light appearance, under the 3:1 a
    /// mark needs. The black mark measured 13.9:1 on the yellow in the
    /// light appearance and 14.9:1 in the dark, in the previews' renders.
    private var sign: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(.black, .yellow)
            .accessibilityHidden(true)
    }
}

/// A button named for the rig, which opens its controls in a popover.
private struct RigButton: View {
    let rig: PlayModel
    let showPlay: () -> Void
    @State private var isOpen = false

    var body: some View {
        Button {
            isOpen.toggle()
        } label: {
            Label(rig.title, systemImage: "guitars")
        }
        .labelStyle(.iconOnly)
        .help("\(rig.title) is on. Show its controls.")
        // Told from the rig's own button of the same name, which opens Play.
        .accessibilityHint("Shows the rig's controls")
        .popover(named: "Rig", isPresented: $isOpen, arrowEdge: .top) {
            RigPopover(rig: rig, showPlay: showPlay)
        }
        // The popover's anchor gone, so it never opens by itself once the
        // button comes back.
        .onDisappear { isOpen = false }
    }
}

/// The next section's rig, over the bar's end while the song plays
/// toward it: "Chorus coming: B, Crunch", on one line, cut short where
/// it is offered less room.
struct UpcomingRig: View {
    let rig: PlayModel
    let player: PlayerModel?

    var body: some View {
        if let next = player?.upcomingRig(current: rig.slot) {
            Text("\(next.section) coming: \(next.slot.name), \(rig.rigs[next.slot.rawValue].name)")
                .font(.caption2)
                .lineLimit(1)
                .offset(y: -14)
        }
    }
}

/// The guitar's level, read while the rig is on, whatever the screen:
/// green, yellow when too hot.
private struct RigLevel: View {
    let rig: PlayModel

    var body: some View {
        // Drawn over a meter that never moves, so its level, read 20
        // times a second, doesn't lay the bar out again each time.
        ProgressView(value: Double(rig.level))
            .frame(width: 44)
            .tint(rig.level > 0.9 ? .yellow : .green)
            .accessibilityLabel("Guitar input level")
            .laidOut(as: ProgressView(value: 0).frame(width: 44))
    }
}

/// The rig's level, which one (opening Play), Previous and Next, the
/// tuner, and Stop; the first of them, Previous, focused as the popover
/// holding them opens, where `focusesFirst` is given.
private struct RigControls: View {
    let rig: PlayModel
    let showPlay: () -> Void
    var focusesFirst: FocusState<Bool>.Binding?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 4) {
            RigLevel(rig: rig)
            Button("Previous Rig", systemImage: "chevron.left") { rig.step(by: -1) }
                .labelStyle(.iconOnly)
                .help("Previous rig (⌥⌘[)")
                .focused(ifGiven: focusesFirst)
            Button(action: showPlay) {
                Label(rig.title, systemImage: "guitars")
                    .lineLimit(1)
            }
            .help("The rig is on. Show Play.")
            Button("Next Rig", systemImage: "chevron.right") { rig.step(by: 1) }
                .labelStyle(.iconOnly)
                .help("Next rig (⌥⌘])")
            Button("Tuner", systemImage: "tuningfork") { openWindow(id: "tuner") }
                .labelStyle(.iconOnly)
                .help("Open the tuner (⇧⌘T)")
            // Named as Play's own button is: "Turn Sound Off" with My
            // Pedal's Sound, which has no amp.
            Button(rig.toggleTitle, systemImage: "stop.fill") { rig.toggle() }
                .labelStyle(.iconOnly)
                .help("\(rig.toggleTitle): stop playing your guitar through the Mac")
        }
    }
}

/// The rig's controls the button opens; Show Play closes them, as Play
/// opens behind, and so does Escape. Something in them is focused as
/// they open, for Escape to reach them: with Keyboard navigation on, the
/// first control, ringed as any focused control is; with it off, when no
/// button takes focus, the popover itself, which nothing then rings.
private struct RigPopover: View {
    let rig: PlayModel
    let showPlay: () -> Void
    @FocusState private var popoverFocused: Bool
    @FocusState private var firstFocused: Bool
    @Environment(\.dismiss) private var dismiss
    /// Read as the popover opens, which AppKit says is cheap, and which
    /// no change of the setting is told to.
    private let controlsTakeFocus = NSApplication.shared.isFullKeyboardAccessEnabled

    var body: some View {
        RigControls(
            rig: rig,
            showPlay: {
                dismiss()
                showPlay()
            },
            focusesFirst: $firstFocused
        )
        .padding(16)
        .focusable(!controlsTakeFocus)
        // The popover is the controls alone: a ring round them says
        // nothing. The controls' own rings stay.
        .focusEffectDisabled(!controlsTakeFocus)
        .focused($popoverFocused)
        .defaultFocus(controlsTakeFocus ? $firstFocused : $popoverFocused, true)
        .onKeyPress(.escape) {
            dismiss()
            return .handled
        }
    }
}

extension View {
    /// Focused as `binding` says, where one is given.
    @ViewBuilder
    fileprivate func focused(ifGiven binding: FocusState<Bool>.Binding?) -> some View {
        if let binding { focused(binding) } else { self }
    }
}

#Preview("The rig's controls, as its button opens them") {
    RigPopover(rig: onRig(), showPlay: {})
}

#Preview("In a session, the level and the button") {
    RigInASession(rig: onRig(), player: nil, showsLevel: true, showPlay: {})
        .padding()
}

#Preview("Without a session, its controls, or where they don't fit, its button") {
    VStack(alignment: .trailing, spacing: 12) {
        RigOn(rig: onRig(), showPlay: {})
        RigOn(rig: onRig(), showPlay: {})
            .frame(width: 60)
    }
    .padding()
}

#Preview("The amp stopped by itself: its name, or where it doesn't fit, its sign") {
    VStack(alignment: .trailing, spacing: 12) {
        AmpStopped(rig: stoppedRig(), problem: .devicesChanged, showPlay: {})
        AmpStopped(rig: stoppedRig(), problem: .devicesChanged, showPlay: {})
            .frame(width: 40)
    }
    .padding()
}

#Preview("The amp stopped by itself, in a session: its sign") {
    AmpStoppedInASession(rig: stoppedRig(), problem: .devicesChanged, showPlay: {})
        .padding()
}

/// Play, offline and on, as previews show it.
@MainActor
private func onRig() -> PlayModel {
    let rig = PlayModel(
        journal: PreviewLibrary.practiced().journal, problems: LibraryProblems(), offline: true)
    rig.toggle()
    return rig
}

/// Play, offline, stopped as the sound devices changed.
@MainActor
private func stoppedRig() -> PlayModel {
    PlayModel(
        journal: PreviewLibrary.practiced().journal, problems: LibraryProblems(), offline: true,
        state: .stoppedByItself(.devicesChanged))
}

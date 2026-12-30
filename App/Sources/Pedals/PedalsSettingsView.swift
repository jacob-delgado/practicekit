import PracticeVocabulary
import SwiftUI

/// Settings › Pedals: what each pedal does. Choose an action's Assign…,
/// then press the pedal: a MIDI pedal's press, or a page turner's key.
struct PedalsSettingsView: View {
    @Bindable var model: PedalsModel

    var body: some View {
        Form {
            PedalAssignments(model: model)
        }
        .onAppear { model.start() }
        .onDisappear { model.cancelLearning() }
    }
}

/// Each action and the pedal that does it, with Assign… and Clear, why the
/// last Assign… found nothing, and each MIDI device's status: in Settings
/// and on Play (docs/design.md, *Play*: a Pedal tab). With someone else
/// practicing here too, whose pedals they are, and how to change
/// another's.
struct PedalAssignments: View {
    @Bindable var model: PedalsModel
    /// Who's practicing, whose pedals these are; none in a preview of
    /// one person's.
    @Environment(PeopleModel.self) private var people: PeopleModel?

    var body: some View {
        Section {
            // How to change someone else's, and how to assign one, before
            // the list, not in a footer under 15 rows of it.
            if people?.whoseSettings != nil {
                Text(
                    "Everyone chooses what their pedals do. To change someone else's, choose them in File › Who's Practicing."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            Text("Press Assign…, then the pedal. A page turner's key works too; Escape cancels.")
                .fixedSize(horizontal: false, vertical: true)
            // A latching switch sends "down" one press and "up" the next,
            // and only down is a press (`MIDIPresses`).
            Text("Set a MIDI footswitch to momentary: a latching one works on every other press.")
                .fixedSize(horizontal: false, vertical: true)
            ForEach(ControlAction.allCases, id: \.self) { action in
                // What the pedal is goes under the action, where a long one
                // ("CC 64, channel 1") has the row's width, not the half a
                // form gives its controls.
                LabeledContent {
                    controls(action)
                } label: {
                    Text(action.title)
                    // A label's second line is drawn small and gray, which
                    // fails the contrast audit (App/CLAUDE.md).
                    if let problem = model.learnProblem, problem.action == action {
                        TintedIconLabel.problem(problem.words).font(.body).foregroundStyle(.primary)
                    } else {
                        Text(status(of: action)).font(.body).foregroundStyle(.primary)
                    }
                }
            }
        } header: {
            // Not "Pedals": the sheet and the Settings tab above it say so.
            // Named when there is someone else, whose pedals these aren't.
            Text(
                people?.whoseSettings.map { "What each pedal does, for \($0)" }
                    ?? "What each pedal does"
            )
            .accessibilityAddTraits(.isHeader)
        }
        Section("MIDI devices") {
            if model.devices.isEmpty {
                Text("None connected. Page turners that type keys need nothing connected here.")
            }
            ForEach(model.devices, id: \.name) { device in
                // A form draws a value gray, which fails the audit too.
                LabeledContent(device.name) {
                    Text(device.status).foregroundStyle(.primary)
                }
            }
        }
    }

    /// The pedal that does `action`, or that one is awaited.
    private func status(of action: ControlAction) -> String {
        if model.learning == action { return "Press the pedal…" }
        return model.assignment(for: action) ?? "Not assigned"
    }

    private func controls(_ action: ControlAction) -> some View {
        // Clear always there, unavailable while nothing is assigned, so
        // the buttons keep one column down the list.
        HStack {
            if model.learning == action {
                Button("Cancel") { model.cancelLearning() }
                    .accessibilityLabel("Cancel assigning a pedal to \(action.title)")
            } else {
                Button("Assign…") { model.learn(action) }
                    .accessibilityLabel("Assign a pedal to \(action.title)")
                    .disabled(!model.canAssign)
            }
            Button("Clear") { model.clear(action) }
                .accessibilityLabel("Clear the pedal for \(action.title)")
                .disabled(
                    !model.canAssign || model.learning == action
                        || model.assignment(for: action) == nil)
        }
    }
}

// The pane's assignments without its onAppear, which starts listening for
// MIDI: a preview needs no device.
#Preview("Nothing assigned, no MIDI devices") {
    Form {
        PedalAssignments(model: PedalsModel.preview(ControllerMap()))
    }
    .settingsPane()
}

#Preview("Sam's pedals, Ana practicing here too") {
    var map = ControllerMap()
    map.map(KeyTrigger(keyCode: 121), to: .clean)
    return Form {
        PedalAssignments(model: PedalsModel.preview(map))
    }
    .settingsPane()
    .environment(PeopleModel.preview(.practiced(), adding: ["Ana"]))
}

#Preview("A long name, practicing beside Sam") {
    Form {
        PedalAssignments(model: PedalsModel.preview(ControllerMap()))
    }
    .settingsPane()
    .environment(
        PeopleModel.preview(
            .practiced(), adding: ["Maria Fernanda Castellanos-Whitfield"],
            practicing: "Maria Fernanda Castellanos-Whitfield"))
}

#Preview("A page turner and a MIDI pedal assigned") {
    var map = ControllerMap()
    map.map(KeyTrigger(keyCode: 121), to: .clean)
    map.map(KeyTrigger(keyCode: 116), to: .miss)
    map.map(MIDITrigger(kind: .controlChange, channel: 1, number: 64), to: .playPause)
    return Form {
        PedalAssignments(model: PedalsModel.preview(map))
    }
    .settingsPane()
}

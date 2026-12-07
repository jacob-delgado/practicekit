import Controllers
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
/// and on Play (docs/design.md, *Play*: a Pedal tab).
struct PedalAssignments: View {
    @Bindable var model: PedalsModel

    var body: some View {
        Section {
            ForEach(ControlAction.allCases, id: \.self) { action in
                // What the pedal is goes under the action, where a long one
                // ("CC 64, channel 1") has the row's width, not the half a
                // form gives its controls.
                LabeledContent {
                    controls(action)
                } label: {
                    Text(action.title)
                    Text(status(of: action))
                }
            }
        } header: {
            Text("Pedals")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let problem = model.learnProblem {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(
                    "Press Assign…, then the pedal. A page turner's key works too; Escape cancels."
                )
                .foregroundStyle(.secondary)
            }
        }
        Section("MIDI devices") {
            if model.devices.isEmpty {
                Text("None connected. Page turners that type keys need nothing connected here.")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.devices, id: \.name) { device in
                LabeledContent(device.name, value: device.status)
            }
        }
    }

    /// The pedal that does `action`, or that one is awaited.
    private func status(of action: ControlAction) -> String {
        if model.learning == action { return "Press the pedal…" }
        return model.map.assignment(for: action) ?? "Not assigned"
    }

    private func controls(_ action: ControlAction) -> some View {
        HStack {
            if model.learning == action {
                Button("Cancel") { model.cancelLearning() }
            } else {
                Button("Assign…") { model.learn(action) }
                    .accessibilityLabel("Assign a pedal to \(action.title)")
                if model.map.assignment(for: action) != nil {
                    Button("Clear") { model.clear(action) }
                        .accessibilityLabel("Clear the pedal for \(action.title)")
                }
            }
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

#Preview("A page turner and a MIDI pedal assigned") {
    var map = ControllerMap()
    map.map(KeyTrigger(keyCode: 121, name: "Page Down"), to: .clean)
    map.map(KeyTrigger(keyCode: 116, name: "Page Up"), to: .miss)
    map.map(MIDITrigger(kind: .controlChange, channel: 1, number: 64), to: .playPause)
    return Form {
        PedalAssignments(model: PedalsModel.preview(map))
    }
    .settingsPane()
}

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
                LabeledContent(action.title) { row(action) }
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

    @ViewBuilder
    private func row(_ action: ControlAction) -> some View {
        HStack {
            if model.learning == action {
                Text("Press the pedal…").foregroundStyle(.secondary)
                Button("Cancel") { model.cancelLearning() }
            } else {
                let assignment = model.map.assignment(for: action)
                Text(assignment ?? "Not assigned").foregroundStyle(.secondary)
                Button("Assign…") { model.learn(action) }
                    .accessibilityLabel("Assign a pedal to \(action.title)")
                if assignment != nil {
                    Button("Clear") { model.clear(action) }
                        .accessibilityLabel("Clear the pedal for \(action.title)")
                }
            }
        }
    }
}

// The pane's assignments without its onAppear, which starts listening for
// MIDI: a preview needs no device.
#Preview("No MIDI devices connected") {
    Form {
        PedalAssignments(model: PedalsModel())
    }
    .settingsPane()
}

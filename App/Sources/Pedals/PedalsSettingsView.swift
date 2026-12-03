import Controllers
import SwiftUI

/// Settings › Pedals: what each MIDI pedal or controller does. Choose an
/// action's Assign…, then press the pedal. Page-turner pedals that send key
/// presses need nothing here: they already work as the keyboard.
struct PedalsSettingsView: View {
    @Bindable var model: PedalsModel

    var body: some View {
        Form {
            Section {
                ForEach(ControlAction.allCases, id: \.self) { action in
                    LabeledContent(action.title) {
                        HStack {
                            if model.learning == action {
                                Text("Press the pedal…").foregroundStyle(.secondary)
                                Button("Cancel") { model.cancelLearning() }
                            } else {
                                Text(model.map.trigger(for: action)?.name ?? "Not assigned")
                                    .foregroundStyle(.secondary)
                                Button("Assign…") { model.learn(action) }
                                    .accessibilityLabel("Assign a pedal to \(action.title)")
                                if model.map.trigger(for: action) != nil {
                                    Button("Clear") { model.clear(action) }
                                        .accessibilityLabel("Clear the pedal for \(action.title)")
                                }
                            }
                        }
                    }
                }
            } header: {
                Text("MIDI pedals and controllers")
            } footer: {
                Text(
                    model.sources.isEmpty
                        ? "No MIDI devices are connected. Page-turner pedals that type keys already work."
                        : "Connected: \(model.sources.joined(separator: ", "))."
                )
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 560, height: 520)
        .onAppear { model.start() }
        .onDisappear { model.cancelLearning() }
    }
}

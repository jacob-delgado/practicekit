import AudioEngine
import SwiftUI
import Theory

/// Play's "Play along with" row: the choice, then its own controls.
struct PlayAlongView: View {
    @Bindable var model: PlayAlongModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Play along with", selection: $model.choice) {
                ForEach(PlayAlongModel.Choice.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            // Segmented rather than pop-up pickers: every choice in view, and
            // the audit finds no action on a SwiftUI pop-up button.
            switch model.choice {
            case .nothing:
                EmptyView()
            case .metronome:
                Button("Show Metronome", systemImage: "metronome") {
                    openWindow(id: "metronome")
                }
            case .drone:
                Picker("Key", selection: $model.droneKey) {
                    ForEach(0..<12, id: \.self) { value in
                        Text(PitchClass(value).name()).tag(PitchClass(value))
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                startButton
            case .groove:
                Picker("Groove", selection: $model.grooveStyle) {
                    ForEach(DrumGroove.Style.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                HStack(spacing: 16) {
                    Stepper(
                        "\(Int(model.grooveBPM)) BPM", value: $model.grooveBPM,
                        in: PlayAlongModel.bpmRange, step: 1
                    )
                    .monospacedDigit()
                    .fixedSize()
                    startButton
                }
            }
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onDisappear { model.stop() }
    }

    private var startButton: some View {
        Button(
            model.isPlaying ? "Stop \(model.choice.rawValue)" : "Start \(model.choice.rawValue)",
            systemImage: model.isPlaying ? "stop.fill" : "play.fill"
        ) {
            model.toggle()
        }
    }
}

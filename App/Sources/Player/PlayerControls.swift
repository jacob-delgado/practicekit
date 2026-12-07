import AudioEngine
import Library
import SwiftUI
import Theory

/// The song's controls under the waveform: speed, key, recording, the click
/// on its beats, and how rigs change.
struct PlayerControls: View {
    @Bindable var model: PlayerModel

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow {
                Text("Speed").fontWeight(.medium)
                Slider(value: $model.speed, in: SongSettings.speedRange, step: 0.05)
                    .accessibilityLabel("Speed")
                    .accessibilityValue("\(Int((model.speed * 100).rounded())) percent")
                Text("\(Int((model.speed * 100).rounded()))%").monospacedDigit()
            }
            GridRow {
                Text("Key").fontWeight(.medium)
                // Two labeled buttons rather than a Stepper: plainer for a beginner,
                // and the Stepper's gray arrows fail the contrast audit.
                HStack(spacing: 8) {
                    Button("Lower Key", systemImage: "minus") {
                        model.keyShift = max(model.keyShift - 1, -12)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(model.keyShift == -12)
                    Text(PlayerView.shownKey(model.keyShift, of: model.likelyKey))
                        .monospacedDigit()
                        .frame(minWidth: 80)
                        .accessibilityLabel("Key")
                        .accessibilityValue(
                            PlayerView.spokenKey(model.keyShift, of: model.likelyKey))
                    Button("Raise Key", systemImage: "plus") {
                        model.keyShift = min(model.keyShift + 1, 12)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(model.keyShift == 12)
                }
            }
            GridRow {
                Text("Tuning").fontWeight(.medium)
                Button(tuningLabel) { model.isShowingTuning = true }
                    .accessibilityLabel("Tuning and capo: \(tuningLabel)")
            }
            GridRow {
                Text("Record").fontWeight(.medium)
                Button(
                    model.isRecording ? "Stop Recording" : "Record",
                    systemImage: model.isRecording ? "stop.circle.fill" : "record.circle"
                ) {
                    model.toggleRecording()
                }
                .tint(.red)
                .help("Record yourself playing along (R)")
            }
            if model.hasBeats {
                GridRow {
                    Text("Click").fontWeight(.medium)
                    Toggle(
                        "Click on the song's beats",
                        isOn: Binding(
                            get: { model.clickVolume > 0 },
                            set: { model.clickVolume = $0 ? 0.8 : 0 })
                    )
                    .help("A click that follows the band, even where it speeds up or slows down")
                }
                if model.clickVolume > 0 {
                    GridRow {
                        Text("Beats in a bar").fontWeight(.medium)
                        HStack(spacing: 16) {
                            Picker("Beats in a bar", selection: $model.beatsPerBar) {
                                ForEach([2, 3, 4, 6], id: \.self) { Text("\($0)").tag($0) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .fixedSize()
                            Slider(value: $model.clickVolume, in: 0.05...1)
                                .frame(maxWidth: 160)
                                .accessibilityLabel("Click volume")
                        }
                    }
                }
            }
            if !model.sections.all.isEmpty {
                GridRow {
                    Text("Rig changes").fontWeight(.medium)
                    Picker("Rig changes", selection: $model.rigSwitching) {
                        Text("By Section").tag(SongSections.RigSwitching.bySection)
                        Text("With My Pedal").tag(SongSections.RigSwitching.withPedal)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help("Give a section a rig from its menu above the waveform")
                }
            }
        }
    }
}

extension PlayerControls {
    /// "Standard", or the recording's tuning and capo: "E♭ standard (half
    /// step down), capo 2".
    fileprivate var tuningLabel: String {
        let tuning = model.songTuning
        let capo = tuning.recordedCapo > 0 ? ", capo \(tuning.recordedCapo)" : ""
        return tuning.tuning.name + capo
    }
}

#Preview("A song just opened") {
    PlayerControls(model: .preview(sections: []))
        .frame(width: 720)
        .padding()
}

#Preview("A song in G, up two to A, slowed") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(7), mode: .ionian)
    model.keyShift = 2
    model.speed = 0.85
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Recording, beats found, with sections") {
    let model = PlayerModel.preview()
    model.hasBeats = true
    model.isRecording = true
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

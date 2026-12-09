import AudioEngine
import Library
import SwiftUI
import Theory

/// The song's controls under the waveform: speed, its tempo, key,
/// recording, the click on its beats, and how rigs change.
struct PlayerControls: View {
    @Bindable var model: PlayerModel
    @Environment(TempoCorrector.self) private var corrector: TempoCorrector?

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
                Text("Tempo").fontWeight(.medium)
                tempo
            }
            GridRow {
                Text("Key").fontWeight(.medium)
                PlusMinus(
                    "Key", value: $model.keyShift, in: KeyShift.playable,
                    names: .init(fewer: "Lower Key", more: "Raise Key"),
                    text: model.heardKey.shown, spoken: model.heardKey.spoken, minWidth: 80)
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
                            set: { model.clickVolume = $0 ? Click.songLevel : 0 })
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
                            Button("Move Accent") { model.moveAccent() }
                                .fixedSize()
                                .help(
                                    "Move the accent to the next click, so it falls on each "
                                        + "bar's first beat")
                            Slider(value: $model.clickVolume, in: 0.05...1)
                                .frame(maxWidth: 160)
                                .accessibilityLabel("Click volume")
                        }
                    }
                    if clicksDottedBeats {
                        GridRow {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                            // Primary: the secondary gray fails the contrast
                            // audit at body size.
                            Text("Count the clicks: 6/8 is 2, 12/8 is 4.")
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
    /// The song's tempo, its full speed, opening Song Tempo to correct it;
    /// beside it, while it is as found, the way to confirm it. Read as the
    /// action it is, with the tempo as its value.
    fileprivate var tempo: some View {
        let line = model.tempoLine ?? "Not found"
        return HStack {
            Button(model.tempoLine ?? "Tap Along…") { model.isShowingTempo = true }
                .accessibilityLabel("Song Tempo")
                .accessibilityValue(line)
                .accessibilityInputLabels(["Song Tempo", model.tempoLine ?? "Tap Along"])
                .help("Correct the song's tempo, its full speed (⌥⌘B)")
            if model.isTempoEstimated {
                Button("Sounds Right") {
                    if let corrector { model.confirmTempo(savingWith: corrector) }
                }
                .accessibilityLabel("Tempo Sounds Right")
                .accessibilityInputLabels(["Sounds Right", "Tempo Sounds Right"])
                .help(
                    "Keep the tempo found as the song's full speed. Not sure? Click the tempo "
                        + "to tap along.")
            }
        }
    }

    /// Whether the click plays every third beat found, dotted beats: a
    /// player who reads 6/8 on a tab and picks 6 would hear an accent
    /// every third bar, so the row says how to count them.
    fileprivate var clicksDottedBeats: Bool {
        if case .thinned(every: 3, from: _) = model.clickGrid { return true }
        return false
    }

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
    model.keyShift = .up(2)
    model.speed = 0.85
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("A tempo confirmed") {
    PlayerControls(model: .preview(PreviewLibrary.confirmedTempoSong, sections: []))
        .frame(width: 720)
        .padding()
}

#Preview("No tempo found") {
    PlayerControls(model: .preview(PreviewLibrary.noTempoSong, sections: []))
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

/// The sample song with its beats found at `foundBPM` and its click on,
/// saving into a folder of its own named `name`.
@MainActor
private func clicking(foundBPM: Double, savingIn name: String) -> PlayerModel {
    let model = PlayerModel.preview(withFilesIn: name)
    model.hasBeats = true
    model.foundBeatsBPM = foundBPM
    model.clickVolume = Click.songLevel
    return model
}

#Preview("The click on, its accent moved") {
    let model = clicking(foundBPM: 92, savingIn: "Player Controls Accent")
    model.moveAccent()
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("The click on every third beat found") {
    PlayerControls(model: clicking(foundBPM: 276, savingIn: "Player Controls Thirds"))
        .frame(width: 720)
        .padding()
}

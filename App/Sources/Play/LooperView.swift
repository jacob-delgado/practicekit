import AudioEngine
import Library
import SwiftUI

/// Play's looper: what it keeps time with, the loop's length, and Record,
/// Undo and Clear.
struct LooperView: View {
    @Bindable var model: LooperModel
    /// Stops anything else playing along: one backing at a time.
    let starting: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Looper").fontWeight(.medium)
            Picker("Keep time with", selection: $model.backing) {
                ForEach(DrumGroove.Style.allCases) {
                    Text($0.rawValue).tag(LooperModel.Backing.groove($0))
                }
                Text("Click").tag(LooperModel.Backing.click)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .disabled(!model.isEmpty)
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    TempoField(bpm: $model.bpm, range: PlayAlongModel.bpmRange)
                    Stepper("Tempo", value: $model.bpm, in: PlayAlongModel.bpmRange, step: 1)
                        .labelsHidden()
                }
                .fixedSize()
                .disabled(!model.isEmpty)
                Picker("Bars", selection: $model.bars) {
                    ForEach([1, 2, 4], id: \.self) {
                        Text("\($0) bar\($0 == 1 ? "" : "s")").tag($0)
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .disabled(!model.isEmpty)
            }
            Picker("Record", selection: $model.throughRig) {
                Text("Through the Rig").tag(true)
                Text("Dry").tag(false)
            }
            .pickerStyle(.segmented)
            .fixedSize()
            if model.isOn {
                HStack(spacing: 12) {
                    Button(model.layers == 0 ? "Record" : "Overdub", systemImage: "record.circle") {
                        model.record()
                    }
                    .disabled(model.phase == .armed || model.phase == .recording)
                    Button("Undo", systemImage: "arrow.uturn.backward") { model.undo() }
                        .disabled(model.layers == 0)
                    Button("Clear", systemImage: "trash") { model.clear() }
                        .disabled(model.layers == 0)
                    Button("Stop Looper", systemImage: "stop.fill") { model.stop() }
                }
                Text(status).foregroundStyle(.secondary)
            } else {
                Button("Start Looper", systemImage: "repeat") {
                    starting()
                    model.start()
                }
            }
        }
        .onDisappear { model.stop() }
    }

    private var status: String {
        switch model.phase {
        case .empty: "Ready: Record starts on the next bar."
        case .armed: "Waiting for the next bar…"
        case .recording: "Recording…"
        case .looping:
            "Looping \(model.bars) bar\(model.bars == 1 ? "" : "s"), \(model.layers) layer\(model.layers == 1 ? "" : "s")."
        }
    }
}

#Preview("Looper off") {
    let play = PlayModel(journal: nil, problems: LibraryProblems(), offline: true)
    return LooperView(model: LooperModel(play: play, offline: true), starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Looper on, ready to record") {
    let play = PlayModel(journal: nil, problems: LibraryProblems(), offline: true)
    let looper = LooperModel(play: play, offline: true)
    looper.start()
    return LooperView(model: looper, starting: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

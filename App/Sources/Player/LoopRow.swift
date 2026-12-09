import SwiftUI

/// The line under the waveform: where the song is, its length, and while
/// a loop is on, its range, the pass, when to stop and Clear Loop; with
/// none, how to set one, which a beginner had no way to guess. On one
/// line where it fits; where it doesn't, as beside a session's steps, the
/// loop goes on a line of its own, then splits over two, so Clear Loop
/// keeps its whole width rather than squeezing to a sliver.
struct LoopRow: View {
    @Bindable var model: PlayerModel

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                position
                Spacer()
                if let loop = model.loop {
                    range(loop)
                    pass
                    stopAfter
                    clearLoop
                } else {
                    howToLoop
                }
                Spacer()
                length
            }
            VStack(alignment: .leading, spacing: 6) {
                clocks
                if let loop = model.loop {
                    HStack {
                        range(loop); pass; stopAfter; clearLoop
                    }
                } else {
                    howToLoop
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                clocks
                if let loop = model.loop {
                    HStack {
                        range(loop); pass
                    }
                    HStack {
                        stopAfter; clearLoop
                    }
                } else {
                    howToLoop.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .monospacedDigit()
    }

    private var clocks: some View {
        HStack {
            position
            Spacer()
            length
        }
    }

    private var position: some View {
        Text(WaveformView.clock(model.positionSeconds))
    }

    private var length: some View {
        Text(WaveformView.clock(model.durationSeconds))
    }

    private func range(_ loop: ClosedRange<Double>) -> some View {
        Text(
            "Loop \(WaveformView.preciseClock(loop.lowerBound))–\(WaveformView.preciseClock(loop.upperBound))"
        )
        .fixedSize()
    }

    private var howToLoop: some View {
        Text("To loop a part, drag across it, or press [ and ] as it plays.")
            .font(.callout)
    }

    private var pass: some View {
        Text("Pass \(model.loopPass)").fixedSize()
    }

    private var stopAfter: some View {
        Picker("Stop after", selection: $model.stopAfterPasses) {
            Text("Never").tag(Int?.none)
            ForEach([3, 5, 10], id: \.self) { Text("\($0) passes").tag(Int?.some($0)) }
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private var clearLoop: some View {
        Button("Clear Loop") { model.setLoop(nil) }.fixedSize()
    }
}

#Preview("A loop, wide") {
    let model = PlayerModel.preview()
    model.setLoop(32...40.5)
    return LoopRow(model: model)
        .frame(width: 852)
        .padding()
}

#Preview("A loop, beside a session's steps") {
    let model = PlayerModel.preview()
    model.setLoop(32...40.5)
    return LoopRow(model: model)
        .frame(width: 333)
        .padding()
}

#Preview("No loop") {
    LoopRow(model: .preview())
        .frame(width: 333)
        .padding()
}

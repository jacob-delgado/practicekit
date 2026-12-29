import AudioEngine
import SwiftUI

/// The line under the waveform: where the song is, its length, and while
/// a loop is on, its range, the time through it, when to stop and Clear
/// Loop; with none, how to set one, which a beginner had no way to guess,
/// or once [ marks a start, where it is and how to end it, with Cancel;
/// and why ] made no loop, when it came at or before the start.
/// On one line where it fits; where it doesn't, as beside a session's
/// steps, the loop goes on a line of its own, then splits over two, then
/// three, so Clear Loop keeps its whole width rather than squeezing to a
/// sliver, and the player is never wider than its pane.
struct LoopRow: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            layouts
            // With a loop on, the line has no room for it: under it.
            if model.loop != nil, let refusal = model.loopEndRefusal {
                Text(PlayerModel.loopEndRefused(refusal))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .monospacedDigit()
    }

    private var layouts: some View {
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
                    loopHint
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
                    loopHint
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
                    loopHint.fixedSize(horizontal: false, vertical: true)
                }
            }
            // The last, so the narrowest: what it needs is the player's
            // least width, and a wider one pushes the whole player past
            // its pane, Clear Loop past the window's edge.
            VStack(alignment: .leading, spacing: 6) {
                clocks
                if let loop = model.loop {
                    HStack {
                        range(loop); pass
                    }
                    // The segments carry the name for VoiceOver.
                    Text("Stop after").accessibilityHidden(true)
                    stopAfter.labelsHidden()
                    clearLoop
                } else {
                    loopHint.fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var clocks: some View {
        HStack {
            position
            Spacer()
            length
        }
    }

    private var position: some View {
        PlayedClock(place: model.place)
    }

    private var length: some View {
        Text(WaveformView.clock(model.durationSeconds))
    }

    private func range(_ loop: ClosedRange<Double>) -> some View {
        Text(PlayerModel.loopRange(loop)).fixedSize()
    }

    @ViewBuilder private var loopHint: some View {
        if let start = model.loopMarker.markedStart {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(
                    model.loopEndRefusal.map(PlayerModel.loopEndRefused)
                        ?? PlayerModel.loopStartMarked(at: start)
                )
                .font(.callout)
                // The way out of a start marked by mistake, on screen; the
                // Playback menu's Clear Loop (\) does the same.
                Button("Cancel") { model.setLoop(nil) }
                    .help("Clear the loop's start (\\)")
                    .fixedSize()
            }
        } else if let refusal = model.loopEndRefusal {
            Text(PlayerModel.loopEndRefused(refusal))
                .font(.callout)
        } else {
            Text("To loop a part, drag across it, or press [ and ] as it plays.")
                .font(.callout)
        }
    }

    /// The time through the loop now playing, "1st time": "pass" is a
    /// word for getting through a step.
    private var pass: some View {
        Text("\(Self.ordinal(model.loopPass)) time").fixedSize()
    }

    private var stopAfter: some View {
        Picker("Stop after", selection: $model.stopAfterPasses) {
            Text("Never").tag(Int?.none)
            ForEach([3, 5, 10], id: \.self) { Text("\($0) Times").tag(Int?.some($0)) }
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    /// `number` as an ordinal: "1st", "2nd", "11th".
    static func ordinal(_ number: Int) -> String {
        ordinals.string(from: number as NSNumber) ?? "\(number)"
    }

    private static let ordinals: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .ordinal
        return formatter
    }()

    private var clearLoop: some View {
        Button("Clear Loop") { model.setLoop(nil) }.fixedSize()
    }
}

/// The whole seconds played: a view of its own, drawn again once a
/// second as the song plays, and the row around it not at all.
private struct PlayedClock: View {
    let place: SongPlace

    var body: some View {
        Text(WaveformView.clock(Double(place.wholeSeconds)))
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

#Preview("A loop's start marked") {
    let model = PlayerModel.preview()
    model.seek(toSeconds: 32)
    model.setLoopStart()
    return LoopRow(model: model)
        .frame(width: 852)
        .padding()
}

#Preview("A loop's start marked, beside a session's steps") {
    let model = PlayerModel.preview()
    model.seek(toSeconds: 32)
    model.setLoopStart()
    return LoopRow(model: model)
        .frame(width: 333)
        .padding()
}

#Preview("An end pressed before the loop's start") {
    let model = PlayerModel.preview()
    model.seek(toSeconds: 32)
    model.setLoopStart()
    model.seek(toSeconds: 20)
    model.setLoopEnd()
    return LoopRow(model: model)
        .frame(width: 852)
        .padding()
}

#Preview("An end pressed before a loop's start, beside a session's steps") {
    let model = PlayerModel.preview()
    model.setLoop(32...40.5)
    model.seek(toSeconds: 20)
    model.setLoopEnd()
    return LoopRow(model: model)
        .frame(width: 333)
        .padding()
}

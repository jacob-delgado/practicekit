import AudioEngine
import Library
import SwiftUI

/// The song's waveform: the mix, or with Show Stems a lane for the mix as
/// heard (following mute and solo) above a lane for each stem, zoomed in
/// up to 16 times around the play position.
struct PlayerWaveform: View {
    @Bindable var model: PlayerModel

    var body: some View {
        // Worked out here, not each display frame: they change only with the
        // mixer and the zoom.
        let mixed = model.zoom > 1 || model.showsStems ? model.mixedPeaks : model.peaks
        VStack(alignment: .leading, spacing: 6) {
            // Redrawn on every display frame while playing, so the playhead,
            // and a zoomed waveform scrolling under it, move smoothly.
            TimelineView(.animation(paused: !model.animatesPlayhead)) { _ in
                let position = model.livePositionSeconds()
                if model.showsStems {
                    lanes(mixed: mixed, at: position)
                } else {
                    waveform(peaks: mixed, at: position, height: 120)
                }
            }
            controls
        }
    }

    private func lanes(mixed: [Float], at position: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            lane("Mix as heard", peaks: mixed, at: position, height: 70, faded: false)
            ForEach(Stem.allCases, id: \.self) { stem in
                lane(
                    stem.displayName, peaks: model.stemPeaks[stem] ?? [], at: position,
                    height: 44, faded: !model.isHeard(stem))
            }
        }
    }

    private func lane(
        _ name: String, peaks: [Float], at position: Double, height: CGFloat, faded: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(faded ? "\(name) (not heard)" : name)
                .font(.caption).foregroundStyle(.secondary)
            waveform(peaks: peaks, at: position, height: height, faded: faded)
                .accessibilityLabel("\(name) waveform")
        }
    }

    private func waveform(
        peaks: [Float], at position: Double, height: CGFloat, faded: Bool = false
    ) -> some View {
        WaveformView(
            peaks: peaks, durationSeconds: model.durationSeconds,
            positionSeconds: position, loop: model.loop,
            seek: { model.seek(toSeconds: $0) }, setLoop: { model.setLoop($0) },
            window: model.window(around: position), minHeight: height, isFaded: faded)
    }

    private var controls: some View {
        HStack(spacing: 12) {
            Toggle("Show Stems", isOn: $model.showsStems)
            Spacer()
            Button("Zoom Out", systemImage: "minus.magnifyingglass") { model.zoomOut() }
                .labelStyle(.iconOnly)
                .disabled(model.zoom <= 1)
            Text(model.zoom <= 1 ? "Whole song" : "\(Int(model.zoom))×")
                .monospacedDigit().frame(minWidth: 80)
                .accessibilityLabel("Zoom")
                .accessibilityValue(model.zoom <= 1 ? "Whole song" : "\(Int(model.zoom))×")
            Button("Zoom In", systemImage: "plus.magnifyingglass") { model.zoomIn() }
                .labelStyle(.iconOnly)
                .disabled(model.zoom >= PlayerModel.maximumZoom)
        }
    }
}

#Preview("Whole song") {
    PlayerWaveform(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("Stems, a loop, zoomed in 4×") {
    let model = PlayerModel.preview()
    model.showsStems = true
    model.zoom = 4
    let chorus = PlayerModel.previewChorus
    model.setLoop(chorus.start...chorus.end)
    model.seek(toSeconds: chorus.start)
    return PlayerWaveform(model: model)
        .frame(width: 720)
        .padding()
}

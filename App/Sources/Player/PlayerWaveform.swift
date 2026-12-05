import AudioEngine
import Library
import SwiftUI

/// The song's waveform: the mix, or with Show Stems a lane for the mix as
/// heard (following mute and solo) above a lane for each stem, zoomed in
/// up to 16 times around the play position.
struct PlayerWaveform: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if model.showsStems {
                lanes
            } else {
                waveform(peaks: model.zoom > 1 ? model.mixedPeaks : model.peaks, height: 120)
            }
            controls
        }
    }

    private var lanes: some View {
        VStack(alignment: .leading, spacing: 4) {
            lane("Mix as heard", peaks: model.mixedPeaks, height: 70, faded: false)
            ForEach(Stem.allCases, id: \.self) { stem in
                lane(
                    stem.displayName, peaks: model.stemPeaks[stem] ?? [], height: 44,
                    faded: !model.isHeard(stem))
            }
        }
    }

    private func lane(_ name: String, peaks: [Float], height: CGFloat, faded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(faded ? "\(name) (not heard)" : name)
                .font(.caption).foregroundStyle(.secondary)
            waveform(peaks: peaks, height: height, faded: faded)
                .accessibilityLabel("\(name) waveform")
        }
    }

    private func waveform(peaks: [Float], height: CGFloat, faded: Bool = false) -> some View {
        WaveformView(
            peaks: peaks, durationSeconds: model.durationSeconds,
            positionSeconds: model.positionSeconds, loop: model.loop,
            seek: { model.seek(toSeconds: $0) }, setLoop: { model.setLoop($0) },
            window: model.window, minHeight: height, isFaded: faded)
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

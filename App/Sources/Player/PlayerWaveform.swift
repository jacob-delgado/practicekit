import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI

/// The song's waveform: the mix, or with Each instrument a lane for what
/// is heard (following mute and solo) above a lane for each stem, zoomed
/// in up to 16 times around the play position; under it, what else the
/// player shows, and zoom.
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
                VStack(alignment: .leading, spacing: 2) {
                    // Zoomed in, where in the song isn't seen at a glance.
                    if let window = model.window(around: position) {
                        TimeRuler(window: window)
                    }
                    if model.showsStems {
                        lanes(mixed: mixed, at: position)
                    } else {
                        waveform(peaks: mixed, at: position, height: 120)
                    }
                }
            }
            controls
        }
    }

    private func lanes(mixed: [Float], at position: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            lane("What you hear", peaks: mixed, at: position, height: 70, faded: false)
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
                .font(.caption)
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

    /// What else the player shows, and zoom: on one line where they fit,
    /// else the checkboxes wrapping above zoom, as beside a session's
    /// steps.
    private var controls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                HStack(spacing: 12) { shown }.showGroup()
                Spacer()
                zoom
            }
            VStack(alignment: .leading, spacing: 8) {
                FlowLayout(spacing: 12) { shown }.showGroup()
                HStack(spacing: 12) {
                    Spacer()
                    zoom
                }
            }
        }
    }

    /// On the player, not only in the View menu, where a beginner didn't
    /// find them.
    @ViewBuilder private var shown: some View {
        Text("Show:")
        Toggle("Each instrument", isOn: $model.showsStems)
        Toggle("Chords", isOn: Bindable(model.chordLane).isShown)
        Toggle("Tab", isOn: Bindable(model.tabLane).isShown)
        Toggle("Notes", isOn: $model.showsNotes)
        Toggle("Lyrics", isOn: $model.showsLyrics)
    }

    @ViewBuilder private var zoom: some View {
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

extension View {
    /// The Show checkboxes as one labeled container.
    fileprivate func showGroup() -> some View {
        accessibilityElement(children: .contain).accessibilityLabel("Show")
    }
}

#Preview("Beside a session's steps") {
    PlayerWaveform(model: .preview())
        .frame(width: 333)
        .padding()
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

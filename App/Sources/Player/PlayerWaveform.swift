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
            if model.zoom > 1 {
                // Zoomed in, the song scrolls under the playhead, so all of
                // it is drawn again on every display frame while playing.
                TimelineView(.animation(paused: !model.scrollsWaveform)) { _ in
                    let position = model.livePositionSeconds()
                    let window = model.window(around: position)
                    VStack(alignment: .leading, spacing: 2) {
                        // Where in the song isn't seen at a glance.
                        if let window {
                            TimeRuler(window: window)
                        }
                        shapes(
                            mixed: mixed,
                            at: LaneSpan(
                                playhead: WaveformPlayhead(
                                    seconds: { position }, place: model.place),
                                window: window))
                    }
                }
            } else {
                // The whole song: only the playhead moves, in a view of its
                // own, at the position the model already tells of about
                // thirty times a second, so the shapes under it are drawn
                // once and no timeline runs the window's every display
                // frame.
                shapes(
                    mixed: mixed,
                    at: LaneSpan(
                        playhead: WaveformPlayhead(
                            seconds: { model.positionSeconds }, place: model.place),
                        window: nil))
            }
            controls
        }
    }

    /// Where a waveform's lanes stand: the playhead, and the seconds
    /// shown when zoomed in.
    private struct LaneSpan {
        let playhead: WaveformPlayhead
        let window: ClosedRange<Double>?
    }

    /// The mix's waveform, or with Each instrument a lane for each.
    @ViewBuilder
    private func shapes(mixed: [Float], at span: LaneSpan) -> some View {
        if model.showsStems {
            VStack(alignment: .leading, spacing: 4) {
                lane("What you hear", peaks: mixed, at: span, height: 70, faded: false)
                ForEach(Stem.allCases, id: \.self) { stem in
                    lane(
                        stem.displayName, peaks: model.stemPeaks[stem] ?? [], at: span,
                        height: 44, faded: !model.isHeard(stem))
                }
            }
        } else {
            waveform(peaks: mixed, at: span, height: 120)
        }
    }

    private func lane(
        _ name: String, peaks: [Float], at span: LaneSpan, height: CGFloat, faded: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(faded ? "\(name) (not heard)" : name)
                .font(.caption)
            waveform(peaks: peaks, at: span, height: height, faded: faded)
                .accessibilityLabel("\(name) waveform")
        }
    }

    private func waveform(
        peaks: [Float], at span: LaneSpan, height: CGFloat, faded: Bool = false
    ) -> some View {
        WaveformView(
            peaks: peaks, durationSeconds: model.durationSeconds, playhead: span.playhead,
            loop: model.loop, seek: { model.seek(toSeconds: $0) }, setLoop: { model.setLoop($0) },
            window: span.window, minHeight: height, isFaded: faded)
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

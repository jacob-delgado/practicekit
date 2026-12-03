import Library
import SwiftUI

/// The player for one song: its waveform, speed and key, with transport in
/// the toolbar and the mixer in the Inspector.
struct PlayerView: View {
    @State private var model: PlayerModel
    @State private var showsMixer = false

    init(song: Song) {
        _model = State(initialValue: PlayerModel(song: song))
    }

    var body: some View {
        content
            .navigationTitle(model.song.name)
            .navigationSubtitle(subtitle)
            .toolbar { toolbar }
            .inspector(isPresented: $showsMixer) {
                MixerInspector(model: model)
                    .inspectorColumnWidth(min: 260, ideal: 300)
            }
            .focusedSceneValue(\.player, model)
            .task { await model.load() }
            .task(id: model.isPlaying) { await followPlayback() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Loading stems…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            EmptyStateView(
                title: "Can’t Play This Song", symbol: "exclamationmark.triangle", message: message)
        case .ready:
            ready
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 20) {
            WaveformView(
                peaks: model.peaks, durationSeconds: model.durationSeconds,
                positionSeconds: model.positionSeconds, loop: model.loop,
                seek: { model.seek(toSeconds: $0) }, setLoop: { model.setLoop($0) })
            HStack {
                Text(WaveformView.clock(model.positionSeconds))
                Spacer()
                if model.loop != nil {
                    Button("Clear Loop") { model.setLoop(nil) }
                }
                Spacer()
                Text(WaveformView.clock(model.durationSeconds))
            }
            .monospacedDigit()
            controls
        }
        .padding(24)
    }

    private var controls: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow {
                Text("Speed")
                Slider(value: $model.speed, in: 0.5...1.25, step: 0.05)
                    .accessibilityLabel("Speed")
                    .accessibilityValue("\(Int((model.speed * 100).rounded())) percent")
                Text("\(Int((model.speed * 100).rounded()))%").monospacedDigit()
            }
            GridRow {
                Text("Key")
                Stepper(value: $model.keyShift, in: -12...12) {
                    Text(model.keyShift == 0 ? "Original" : String(format: "%+d", model.keyShift))
                }
                .accessibilityLabel("Key")
                .accessibilityValue(
                    model.keyShift == 0 ? "Original" : "\(model.keyShift) semitones")
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill"
            ) {
                model.togglePlay()
            }
            .disabled(model.phase != .ready)
        }
        ToolbarItem(placement: .primaryAction) {
            Button(showsMixer ? "Hide Mixer" : "Show Mixer", systemImage: "slider.vertical.3") {
                showsMixer.toggle()
            }
        }
    }

    private var subtitle: String {
        guard let bpm = model.song.info.tempoBPM else { return "" }
        return "\(Int(bpm.rounded())) BPM"
    }

    /// Follows the play position on every display frame while playing.
    private func followPlayback() async {
        while model.isPlaying, !Task.isCancelled {
            model.refreshPosition()
            try? await Task.sleep(for: .milliseconds(33))
        }
        model.refreshPosition()
    }
}

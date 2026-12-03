import Journal
import Library
import SwiftUI

/// The player for one song: its waveform, speed and key, with transport in
/// the toolbar and the mixer in the Inspector.
struct PlayerView: View {
    @State private var model: PlayerModel
    @State private var showsMixer = false

    @Environment(SongStatusModel.self) private var songStatus: SongStatusModel?
    @State private var time: SongTime?
    private let recordsPlaying: Bool

    /// The player for `song`. Outside a session, playing it is recorded as
    /// just playing; in a session it is practice, recorded by the session.
    init(song: Song, recordsPlaying: Bool = true) {
        _model = State(initialValue: PlayerModel(song: song))
        self.recordsPlaying = recordsPlaying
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
            .task {
                if recordsPlaying {
                    model.onPlayed = { [song = model.song, songStatus] start, seconds in
                        songStatus?.recordPlay(of: song, from: start, seconds: seconds)
                    }
                }
                await model.load()
            }
            .task(id: model.isPlaying) { time = songStatus?.time(on: model.song) }
            .onDisappear { model.reportPlaying() }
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
            HStack(spacing: 16) {
                CoverArtView(url: model.song.coverArt, fallbackSymbol: "music.note", size: 72)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.song.name).font(.title.bold())
                    if let songStatus {
                        Picker(
                            "Status",
                            selection: Binding(
                                get: { songStatus.status(of: model.song) },
                                set: {
                                    if let status = $0 { songStatus.set(status, for: model.song) }
                                })
                        ) {
                            ForEach(SongProgress.Status.allCases, id: \.self) { status in
                                Text(SongStatusModel.title(status)).tag(Optional(status))
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        // Not fixed in size: with the mixer open the player is
                        // narrow, and a fixed control would push the mixer off
                        // the window.
                        .frame(maxWidth: 460)
                    }
                    if let time {
                        Text(Self.describe(time))
                    }
                }
            }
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
                Text("Speed").fontWeight(.medium)
                Slider(value: $model.speed, in: 0.5...1.25, step: 0.05)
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
                    Text(model.keyShift == 0 ? "Original" : String(format: "%+d", model.keyShift))
                        .monospacedDigit()
                        .frame(minWidth: 64)
                        .accessibilityLabel("Key")
                        .accessibilityValue(Self.spokenKey(model.keyShift))
                    Button("Raise Key", systemImage: "plus") {
                        model.keyShift = min(model.keyShift + 1, 12)
                    }
                    .labelStyle(.iconOnly)
                    .disabled(model.keyShift == 12)
                }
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

    /// "Original", or "Up 2 semitones" / "Down 1 semitone", for VoiceOver.
    static func spokenKey(_ shift: Int) -> String {
        guard shift != 0 else { return "Original" }
        let steps = abs(shift) == 1 ? "1 semitone" : "\(abs(shift)) semitones"
        return (shift > 0 ? "Up " : "Down ") + steps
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

    /// "2 hr 10 min practiced, 35 min just playing, back 2 times since you could play it".
    static func describe(_ time: SongTime) -> String {
        func span(_ seconds: Double) -> String {
            Duration.seconds((seconds / 60).rounded() * 60).formatted(
                .units(allowed: [.hours, .minutes], width: .abbreviated))
        }
        var parts = [
            "\(span(time.practiceSeconds)) practiced", "\(span(time.playingSeconds)) just playing",
        ]
        if time.revisits > 0 {
            parts.append(
                "back \(time.revisits) \(time.revisits == 1 ? "time" : "times") since you could play it"
            )
        }
        return parts.joined(separator: ", ")
    }
}

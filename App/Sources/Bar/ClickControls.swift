import SwiftUI

/// The click in the bar on every screen: start and stop (⌘K), slower and
/// faster, tap a tempo, and the beat lights; the tempo opens the Metronome
/// window for the rest. In a step played to the click, the bar says when
/// it is off. While a song plays on found beats, the click is the song's.
struct ClickControls: View {
    /// The tempo the session's step is played at, if it has one.
    let stepTempo: Int?
    /// The song in the bar, whose beats the click follows while it plays.
    let player: PlayerModel?
    @Environment(MetronomeModel.self) private var metronome
    @Environment(\.openWindow) private var openWindow

    private var click: Click { Click(metronome: metronome, player: player) }

    var body: some View {
        HStack(spacing: 6) {
            Button(click.isRunning ? "Stop the Click" : "Start the Click", systemImage: "metronome")
            {
                click.toggle()
            }
            .help("Start or stop the click (⌘K)")
            switch click {
            case .song(let song): songTempo(song)
            case .metronome: metronomeTempo
            }
        }
        // The song's beats take over a running click: two would fight.
        .onChange(of: player?.isPlaying == true && player?.hasBeats == true) { _, songClicks in
            guard songClicks, metronome.isRunning, let player else { return }
            metronome.toggle()
            player.clickVolume = Click.songLevel
        }
        .task(id: metronome.isRunning) {
            while metronome.isRunning, !Task.isCancelled {
                metronome.pollBeat()
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Metronome")
    }

    private func songTempo(_ song: PlayerModel) -> some View {
        Text(song.playingTempoBPM.map { "\($0) BPM, on the song's beats" } ?? "On the song's beats")
            .monospacedDigit()
    }

    @ViewBuilder
    private var metronomeTempo: some View {
        Button("Slower", systemImage: "minus") { metronome.nudge(-5) }
            .labelStyle(.iconOnly)
        Button("\(Int(metronome.settings.tempoBPM)) BPM") { openWindow(id: "metronome") }
            .monospacedDigit()
            .help("Open the Metronome window")
        Button("Faster", systemImage: "plus") { metronome.nudge(5) }
            .labelStyle(.iconOnly)
        Button("Tap") { metronome.tap() }
        BeatLights(
            beats: metronome.settings.beatsPerBar, beat: metronome.isRunning ? metronome.beat : nil)
        if let stepTempo, !metronome.isRunning {
            Text("Click off: this step plays at \(stepTempo) BPM")
                .foregroundStyle(.orange)
        }
    }
}

/// A light a beat, the first larger: which beat of the bar just clicked.
private struct BeatLights: View {
    let beats: Int
    let beat: Int?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<beats, id: \.self) { index in
                Circle()
                    .strokeBorder(.secondary, lineWidth: beat == index ? 0 : 1.5)
                    .background(
                        Circle().fill(
                            beat == index ? (index == 0 ? Color.orange : .accentColor) : .clear)
                    )
                    .frame(width: index == 0 ? 11 : 8, height: index == 0 ? 11 : 8)
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("A step's click, off") {
    ClickControls(stepTempo: 80, player: nil)
        .environment(MetronomeModel(offline: true))
        .padding()
}

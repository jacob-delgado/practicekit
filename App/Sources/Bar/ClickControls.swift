import SwiftUI

/// The click in the bar on every screen: start and stop (⌘K), slower and
/// faster, tap a tempo, and the beat lights; the tempo opens the Metronome
/// window for the rest. In a step played to the click, the bar says when
/// it is off.
struct ClickControls: View {
    /// The tempo the session's step is played at, if it has one.
    let stepTempo: Int?
    @Environment(MetronomeModel.self) private var metronome
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: 6) {
            Button(
                metronome.isRunning ? "Stop the Click" : "Start the Click", systemImage: "metronome"
            ) {
                metronome.toggle()
            }
            .help("Start or stop the click (⌘K)")
            metronomeTempo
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
    ClickControls(stepTempo: 80)
        .environment(MetronomeModel(offline: true))
        .padding()
}

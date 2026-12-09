import Metronome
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
        // As much as fits: everything, with a step's "Click off" said in
        // words; everything; the button and the tempo; the button alone. ⌘K
        // starts and stops it in any of them, and the button always carries
        // "Click off".
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                full
                if let stepTempo, !metronome.isRunning {
                    Text("This step plays at \(stepTempo) BPM")
                }
            }
            .fixedSize()
            full
            HStack(spacing: 6) {
                toggle
                if case .metronome = click { tempoButton }
            }
            .fixedSize()
            toggle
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

    private var full: some View {
        HStack(spacing: 6) {
            toggle
            switch click {
            case .song(let song): songTempo(song)
            case .metronome: metronomeTempo
            }
        }
        .fixedSize()
    }

    /// Start or stop: an icon, like the transport beside it, filled while
    /// it clicks and outlined while it doesn't. No color of its own: an
    /// orange off read as on, or as a warning.
    private var toggle: some View {
        Button(
            click.isRunning ? "Stop the Click" : "Start the Click",
            systemImage: click.isRunning ? "metronome.fill" : "metronome"
        ) {
            click.toggle()
        }
        .labelStyle(.iconOnly)
        .help(offInStep ?? "Start or stop the click (⌘K)")
        .accessibilityValue(offInStep ?? "")
        .fixedSize()
    }

    /// The click's tempo, named so it isn't read as the song's beside it,
    /// and saying when the click is off, opening the Metronome window for
    /// the rest. A button, not a pop-up menu, which assistive apps can't
    /// press.
    private var tempoButton: some View {
        let tempo = Int(metronome.settings.tempoBPM)
        return Button(metronome.isRunning ? "Click: \(tempo) BPM" : "Click off (\(tempo) BPM)") {
            openWindow(id: "metronome")
        }
        .monospacedDigit()
        .fixedSize()
        .help(offInStep ?? "Open the Metronome window")
    }

    /// "Click off: this step plays at 80 BPM", in a step with a tempo
    /// whose click is off.
    private var offInStep: String? {
        guard let stepTempo, !metronome.isRunning else { return nil }
        return "Click off: this step plays at \(stepTempo) BPM"
    }

    /// "Click: 92 BPM, on the song's beats", the tempo the click plays
    /// at, or "Click off (…)" while the song's click is off. Until the
    /// song's tempo is confirmed, or when the click can't play it, it plays
    /// the beats found, and says so: "on the beats found (song's tempo:
    /// 104)".
    private func songTempo(_ song: PlayerModel) -> some View {
        let tempo = song.clickTempoBPM.map { "\($0) BPM, " } ?? ""
        let missed = song.tempoTheClickMisses
        let whose =
            song.song.info.isTempoConfirmed && missed == nil
            ? "on the song's beats" : "on the beats found"
        // At a slower speed the two can round to one number: then it says
        // nothing more.
        let songs = missed.flatMap { $0 == song.clickTempoBPM ? nil : " (song's tempo: \($0))" }
        let beats = tempo + whose + (songs ?? "")
        return Text(song.clickVolume > 0 ? "Click: \(beats)" : "Click off (\(beats))")
            .monospacedDigit()
            .help(
                "Clicking twice a beat, or on every other? Correct the tempo in Song Tempo… (⌥⌘B)")
    }

    @ViewBuilder
    private var metronomeTempo: some View {
        Button("Slower", systemImage: "minus") { metronome.nudge(-5) }
            .labelStyle(.evenIcon)
        tempoButton
        Button("Faster", systemImage: "plus") { metronome.nudge(5) }
            .labelStyle(.evenIcon)
        Button("Tap") { metronome.tap() }
        BeatLights(settings: metronome.settings, beat: metronome.isRunning ? metronome.beat : nil)
    }
}

/// A light a beat, which beat of the bar just clicked, drawn as the
/// Metronome window draws them: an accent larger and amber, a strong
/// accent largest, a silent beat an empty dashed ring, and a gap between
/// the bar's groups.
private struct BeatLights: View {
    let settings: MetronomeSettings
    let beat: Int?

    var body: some View {
        let groupStarts = Set(settings.beatGroups.dropFirst().map(\.lowerBound))
        HStack(spacing: 4) {
            ForEach(0..<settings.beatsPerBar, id: \.self) { index in
                light(index).padding(.leading, groupStarts.contains(index) ? 4 : 0)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func light(_ index: Int) -> some View {
        let emphasis = settings.emphasis(ofBeat: index)
        let size: CGFloat = emphasis == .strongAccent ? 13 : emphasis.isAccented ? 11 : 8
        Group {
            if let color = emphasis.lightColor {
                // Unlit, dimmer but still its color, as the window's are,
                // so the accents show while the click is stopped.
                Circle()
                    .fill(color.opacity(beat == index ? 1 : 0.4))
                    .overlay(Circle().strokeBorder(.secondary, lineWidth: beat == index ? 0 : 1))
            } else {
                // Its turn rings it solid, though it doesn't click.
                Circle().strokeBorder(
                    beat == index ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary),
                    style: StrokeStyle(lineWidth: 1, dash: beat == index ? [] : [2, 2]))
            }
        }
        .frame(width: size, height: size)
    }
}

/// The click as the bar holds it, `width` wide.
@MainActor
private func clickPreview(
    stepTempo: Int? = nil, player: PlayerModel? = nil, metronome: MetronomeModel,
    width: CGFloat = 720
) -> some View {
    ClickControls(stepTempo: stepTempo, player: player)
        .environment(metronome)
        .frame(width: width, alignment: .leading)
        .padding()
}

/// A metronome already clicking, offline.
@MainActor
private func clickingMetronome() -> MetronomeModel {
    let metronome = MetronomeModel(offline: true)
    metronome.toggle()
    return metronome
}

/// The sample song with its beats found, its own click `on` or off; its
/// click's level saves into a folder of its own.
@MainActor
private func songWithBeats(clicking on: Bool) -> PlayerModel {
    let player = PlayerModel.preview(withFilesIn: "Click Controls")
    player.hasBeats = true
    player.foundBeatsBPM = player.song.info.tempoBPM
    if on { player.clickVolume = Click.songLevel }
    return player
}

#Preview("Off") {
    clickPreview(metronome: MetronomeModel(offline: true))
}

#Preview("A step's click, off") {
    clickPreview(stepTempo: 80, metronome: MetronomeModel(offline: true))
}

#Preview("Clicking") {
    clickPreview(metronome: clickingMetronome())
}

#Preview("Clicking 7/8 grouped 2+2+3") {
    let metronome = MetronomeModel(offline: true)
    let meter = Meter(beats: 7, noteValue: 8)
    metronome.settings.setMeter(meter)
    if let grouping = meter.groupings.first { metronome.settings.apply(.grouped(grouping)) }
    metronome.toggle()
    return clickPreview(metronome: metronome)
}

#Preview("Clicking, dark") {
    clickPreview(metronome: clickingMetronome())
        .preferredColorScheme(.dark)
}

#Preview("On the song's beats, off") {
    clickPreview(player: songWithBeats(clicking: false), metronome: MetronomeModel(offline: true))
}

#Preview("On the song's beats, clicking") {
    clickPreview(player: songWithBeats(clicking: true), metronome: MetronomeModel(offline: true))
}

#Preview("Narrow: the button and the tempo") {
    clickPreview(stepTempo: 80, metronome: MetronomeModel(offline: true), width: 200)
}

#Preview("Narrowest: the button alone") {
    clickPreview(stepTempo: 80, metronome: MetronomeModel(offline: true), width: 40)
}

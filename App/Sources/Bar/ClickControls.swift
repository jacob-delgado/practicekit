import Metronome
import SwiftUI

/// The click in the bar on every screen: start and stop (⌘K), slower and
/// faster, tap a tempo, and the beat lights; the tempo opens the Metronome
/// window for the rest. In a step played to the click, the bar says when
/// it is off. While a song plays on found beats, the click is the song's.
struct ClickControls: View {
    /// The song in the window, whose beats the click follows; else the
    /// song the metronome has beside it.
    let player: PlayerModel?
    @Environment(MetronomeModel.self) private var metronome
    @Environment(\.openWindow) private var openWindow

    private var click: Click { Click(metronome: metronome, focused: player) }

    var body: some View {
        // As much as fits: everything, with a step's "Click off" said in
        // words; everything; the button, Slower, the tempo and Faster,
        // without Tap and the lights; the button and the tempo; the button
        // alone. ⌘K starts and stops it in any of them, and the button
        // always carries "Click off".
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                full
                if let stepTempo = click.handOff.stepTempoUnheard {
                    Text("This step plays at \(stepTempo) BPM")
                }
            }
            .fixedSize()
            full
            HStack(spacing: 6) {
                toggle
                if !click.handOff.showsTheSongsClick { nudgedTempo }
            }
            .fixedSize()
            HStack(spacing: 6) {
                toggle
                if !click.handOff.showsTheSongsClick { tempoButton }
            }
            .fixedSize()
            toggle
        }
        // A song's beats take over a metronome running beside it as it
        // plays, or as they're found while it plays: a steady click would
        // fight a band that drifts.
        .onChange(of: songPlaysOnBeats) { _, songClicks in
            guard songClicks else { return }
            click.songStartedPlaying()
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

    /// Whether the song beside the click plays on its found beats.
    private var songPlaysOnBeats: Bool {
        click.player?.isPlaying == true && click.player?.hasBeats == true
    }

    private var full: some View {
        HStack(spacing: 6) {
            toggle
            if click.handOff.showsTheSongsClick, let player = click.player {
                songTempo(player)
            } else {
                metronomeTempo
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
        let tempo = metronome.settings.saidTempo
        return Button(metronome.isRunning ? "Click: \(tempo)" : "Click off (\(tempo))") {
            openWindow(id: "metronome")
        }
        .monospacedDigit()
        .fixedSize()
        .help(offInStep ?? "Open the Metronome window")
    }

    /// "Click off: this step plays at 80 BPM", in a step with a tempo
    /// whose click is off, as the button says Start.
    private var offInStep: String? {
        click.handOff.stepTempoUnheard.map {
            "Click off: this step plays at \($0) BPM"
        }
    }

    /// "Click: 92 BPM, on the song's beats", the tempo the click plays
    /// at, or "Click off (…)" while the song's click is off. Until the
    /// song's tempo is confirmed, or when the click can't play it, it plays
    /// the beats found, and says so: "on the beats found (song's tempo:
    /// 104)".
    private func songTempo(_ song: PlayerModel) -> some View {
        Text(click.songsClickSaid(song))
            .monospacedDigit()
            .help(
                "Clicking twice a beat, or on every other? Correct the tempo in Song Tempo… (⌥⌘B)")
    }

    @ViewBuilder
    private var metronomeTempo: some View {
        nudgedTempo
        // "Tap" alone doesn't say to tap in time, or what it sets.
        Button("Tap") { metronome.tap() }
            .accessibilityLabel("Tap Tempo")
            .help("Tap in time, a few taps or more, to set the click's tempo")
        BeatLights(settings: metronome.settings, beat: metronome.isRunning ? metronome.beat : nil)
    }

    /// Slower, the tempo and Faster: kept when Tap and the lights don't
    /// fit, as a step whose click is too fast is slowed here.
    @ViewBuilder
    private var nudgedTempo: some View {
        Button("Slower", systemImage: "minus") { metronome.nudge(-5) }
            .labelStyle(.evenIcon)
            .help("Click 5 BPM slower")
        tempoButton
        Button("Faster", systemImage: "plus") { metronome.nudge(5) }
            .labelStyle(.evenIcon)
            .help("Click 5 BPM faster")
    }
}

extension Click {
    /// The song's own click as the bar and the Metronome window say it,
    /// on, off, or on for when the song plays.
    func songsClickSaid(_ song: PlayerModel) -> String {
        let beats = song.songClickTempo
        return switch handOff {
        case .songPaused(.waitsForPlay): "Click: \(beats), when the song plays"
        case .songPaused(.off), .songPlaying(clickIsOn: false): "Click off (\(beats))"
        default: "Click: \(beats)"
        }
    }
}

extension MetronomeSettings {
    /// "23 BPM, in eighths": the tempo, kept true, and how the click
    /// spaces it where a click a beat would be too far apart or too close
    /// (``spacing``).
    var saidTempo: String {
        let bpm = "\(Int(tempoBPM.rounded())) BPM"
        return switch spacing {
        case .asSet: bpm
        case .twiceABeat: bpm + ", in eighths"
        case .everyOtherBeat: bpm + ", every other beat"
        }
    }
}

extension PlayerModel {
    /// The tempo the song's own click plays at and what it follows, as
    /// the bar and the Metronome window say it: "92 BPM, on the song's
    /// beats", or "on the beats found (song's tempo: 104)" until the
    /// tempo is confirmed or when the click can't play it.
    var songClickTempo: String {
        let tempo = clickTempoBPM.map { "\($0) BPM, " } ?? ""
        let missed = tempoTheClickMisses
        let whose =
            song.info.isTempoConfirmed && missed == nil
            ? "on the song's beats" : "on the beats found"
        // At a slower speed the two can round to one number: then it says
        // nothing more.
        let songs = missed.flatMap { $0 == clickTempoBPM ? nil : " (song's tempo: \($0))" }
        return tempo + whose + (songs ?? "")
    }
}

/// A light a beat, which beat of the bar just clicked, the Metronome
/// window's lights drawn small, with a gap between the bar's groups.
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

    private func light(_ index: Int) -> some View {
        BeatLight(emphasis: settings.emphasis(ofBeat: index), isLit: beat == index, normal: 8)
    }
}

/// The click as the bar holds it, `width` wide.
@MainActor
private func clickPreview(
    player: PlayerModel? = nil, metronome: MetronomeModel, width: CGFloat = 720
) -> some View {
    ClickControls(player: player)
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
    player.beatSearch = .found
    player.foundBeatsBPM = player.song.info.tempoBPM
    if on { player.songClick.turnOn() }
    return player
}

#Preview("Off") {
    clickPreview(metronome: MetronomeModel(offline: true))
}

#Preview("A step's click, off") {
    clickPreview(metronome: stepClickOff())
}

#Preview("A step's click, clicking at the step's tempo") {
    let metronome = MetronomeModel(offline: true)
    metronome.follow(stepTempo: 80)
    return clickPreview(metronome: metronome)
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

#Preview("Clicking at a quarter of a 92 BPM song, in eighths") {
    let metronome = MetronomeModel(offline: true)
    metronome.settings.tempoBPM = 23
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

#Preview("A paused song's click, on for when it plays") {
    clickPreview(player: songWithBeats(clicking: true), metronome: MetronomeModel(offline: true))
}

#Preview("A paused song's click played on, as ⌘K starts it") {
    let metronome = MetronomeModel(offline: true)
    let player = songWithBeats(clicking: false)
    Click(metronome: metronome, focused: player).toggle()
    return clickPreview(player: player, metronome: metronome)
}

#Preview("A step's own tempo beside a song with beats, clicking") {
    let metronome = MetronomeModel(offline: true)
    metronome.follow(stepTempo: 80)
    return clickPreview(player: songWithBeats(clicking: true), metronome: metronome)
}

#Preview("A step's own tempo beside a song with beats, off") {
    let metronome = MetronomeModel(offline: true)
    metronome.follow(stepTempo: 80)
    metronome.toggle()
    return clickPreview(player: songWithBeats(clicking: true), metronome: metronome)
}

/// A metronome in a step at 80 BPM, its click stopped.
@MainActor
private func stepClickOff() -> MetronomeModel {
    let metronome = MetronomeModel(offline: true)
    metronome.follow(stepTempo: 80)
    metronome.toggle()
    return metronome
}

#Preview("Narrow: the button and the tempo") {
    clickPreview(metronome: stepClickOff(), width: 200)
}

#Preview("Narrowest: the button alone") {
    clickPreview(metronome: stepClickOff(), width: 40)
}

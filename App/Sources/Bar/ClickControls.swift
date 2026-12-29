import AudioEngine
import Metronome
import SwiftUI

/// The click in the bar on every screen: start and stop (⌘K), slower and
/// faster, tap a tempo, and the beat lights; the tempo opens the Metronome
/// window for the rest. In a step played to the click, the bar says when
/// it is off. While the click is a song's own, following the band, the
/// song's speed sets it: − and + are the Playback menu's Slower and
/// Faster, named Song Slower and Song Faster, and Tap is disabled; its
/// title is short, "Click: about 92 BPM", and the rest is said beside it
/// where there's room, and always in its help and to VoiceOver. To
/// VoiceOver it is the Click, whichever click it holds, never the
/// Metronome, as the song's speed is in it too.
struct ClickControls: View {
    /// The song in the window, whose beats the click follows; else the
    /// song the metronome has beside it.
    let player: PlayerModel?
    /// Whether a step's own tempo shows between − and +: as the window's
    /// width says, alike on every step (``SessionForms``).
    var stepsTempo = StepsTempo.kept
    @Environment(MetronomeModel.self) private var metronome
    @Environment(\.openWindow) private var openWindow
    /// The beat of the bar the song's own click last played, which only
    /// the lights read (``ClickLights``).
    @State private var songBeat = ShownBeat()

    private var click: Click { Click(metronome: metronome, focused: player) }

    var body: some View {
        forms
            .task(id: metronome.isRunning) {
                while metronome.isRunning, !Task.isCancelled {
                    metronome.pollBeat()
                    try? await Task.sleep(for: .milliseconds(30))
                }
            }
            .task(id: songsLightsMayTick) {
                while songsLightsMayTick, !Task.isCancelled {
                    songBeat.beat = songWhoseClickShows?.clickBeatHeard
                    try? await Task.sleep(for: .milliseconds(30))
                }
                songBeat.beat = nil
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Click")
    }

    /// As much as fits: everything, with a line in words beside it;
    /// everything. Then the rest gives way a piece at a time: Tap (with a
    /// song's − and +, as the Playback menu's Slower and Faster do that);
    /// the tempo's steady wording, for its short one (``TempoFit``); the
    /// lights; the words, for the number alone between
    /// the metronome's − and +; and those, leaving the button. ⌘K starts
    /// and stops it in any of them, the button always carries "Click off"
    /// in a step, and with no tempo beside it, it says the tempo. Its
    /// ideal is its narrowest, which the bar keeps it to before the rest
    /// gives way (``BarLayout``): the button; or in a step with a tempo
    /// of its own, which is the step's exercise, the tempo between − and
    /// +, its narrowest too, so the step's title is cut before it goes,
    /// and given up for the button on every step only where the window
    /// is too narrow for it even then (``stepsTempo``).
    @ViewBuilder
    private var forms: some View {
        if keepsTheStepsTempo, stepsTempo == .given {
            toggleInPlaceOfTheTempo
        } else if keepsTheStepsTempo {
            NarrowestIdeal {
                ViewThatFits(in: .horizontal) { givingWay }
            }
        } else {
            NarrowestIdeal {
                ViewThatFits(in: .horizontal) {
                    givingWay
                    toggleInPlaceOfTheTempo
                }
            }
        }
    }

    /// The forms down to the number between − and +, widest first.
    @ViewBuilder
    private var givingWay: some View {
        HStack(spacing: 6) {
            full
            if let besideLine { Text(besideLine) }
        }
        .fixedSize()
        full
        toggleAnd {
            keptTempo(.steady)
            lights
        }
        toggleAnd {
            keptTempo(.short)
            lights
        }
        toggleAnd { keptTempo(.short) }
        if songWhoseClickShows == nil {
            toggleAnd { keptTempo(.number) }
        }
    }

    /// Whether the click is a step's own, at its tempo: its − and +, and
    /// the number between them, are the step's exercise.
    private var keepsTheStepsTempo: Bool {
        metronome.stepTempoBPM != nil && songWhoseClickShows == nil
    }

    /// The song whose own click the bar shows, its speed setting the
    /// click's tempo; nil while it shows the metronome.
    private var songWhoseClickShows: PlayerModel? {
        click.handOff.showsTheSongsClick ? click.player : nil
    }

    /// Whether the bar shows the song's own click and its lights may
    /// tick: while it is heard, or while the song plays, which a count-in
    /// can start with the click off.
    private var songsLightsMayTick: Bool {
        guard let song = songWhoseClickShows else { return false }
        return click.isRunning || song.isPlaying
    }

    /// The line beside the click where there's room: the step's tempo
    /// while its click is off, or what to know of the tempo
    /// (``tempoNote``).
    private var besideLine: String? {
        if let stepTempo = click.handOff.stepTempoUnheard {
            return "This step plays at \(stepTempo) BPM"
        }
        return tempoNote
    }

    /// What to know of the tempo that it doesn't say: what the song's own
    /// click's title leaves out (``Click/songsClickNote(_:)``), or that
    /// the metronome follows the song's speed.
    private var tempoNote: String? {
        songWhoseClickShows.map(click.songsClickNote) ?? followingLine
    }

    /// "Following the song's speed", while the metronome clicks at the
    /// tempo it took from the song beside it, its speed moving it, until
    /// the click's own tempo is set (``MetronomeModel/isFollowing(_:)``).
    private var followingLine: String? {
        guard let song = click.player, metronome.isFollowing(song) else { return nil }
        return "Following the song's speed"
    }

    /// How the tempo reads, each in turn where the bar has no room for
    /// the one before: steady, as wide as its longest wording at any
    /// tempo, so nothing after it moves under the pointer as the click
    /// starts and stops or its tempo changes; short, the tempo alone
    /// ("80 BPM", "about 92 BPM"), the button's metronome, filled or not,
    /// saying whether it clicks; or the number alone between − and +.
    /// Beside a song's own tempo, another number, the short forms keep
    /// the click's name: "Click 100 BPM", "Click 100" (``named(_:)``).
    /// The short forms are as wide as three digits too, so a tempo from
    /// 95 to 100 doesn't take the room that keeps the click in its form,
    /// moving + from under the pointer.
    private enum TempoFit {
        case steady, short, number
    }

    /// Why Tap is disabled while the click is a song's.
    private static let songSetsTheClick = "The song's speed sets this click"

    /// The button with `rest` after it, each as wide as it asks.
    private func toggleAnd<Rest: View>(@ViewBuilder _ rest: () -> Rest) -> some View {
        HStack(spacing: 6) {
            toggle(unheard: .icon)
            rest()
        }
        .fixedSize()
    }

    /// Everything: while the click can't play, No Click Sound in words,
    /// and so the tempo alone beside it.
    private var full: some View {
        HStack(spacing: 6) {
            toggle(unheard: .words)
            nudged { tempoButton(click.whyUnheard == nil ? .steady : .short) }
            // "Tap" alone doesn't say to tap in time, or what it sets.
            Button("Tap") { metronome.tap() }
                .accessibilityLabel("Tap Tempo")
                .help(
                    songWhoseClickShows == nil
                        ? "Tap in time, a few taps or more, to set the click's tempo"
                        : Self.songSetsTheClick
                )
                .disabled(songWhoseClickShows != nil)
            lights
        }
        .fixedSize()
    }

    /// A light a beat of the bar, the metronome's or the song's own
    /// click's, lit as each clicks (``ClickLights``).
    private var lights: some View {
        ClickLights(songBar: songWhoseClickShows?.bar.beats, songBeat: songBeat)
    }

    /// The button beside the tempo, which says the rest; or, while the
    /// click can't reach the speakers, the sign that says so, as `unheard`
    /// says.
    @ViewBuilder private func toggle(unheard: ClickUnheard.Fit) -> some View {
        if click.whyUnheard != nil {
            ClickUnheard(fit: unheard, tryAgain: tryAgain)
        } else {
            toggleButton
                .help(offInStep ?? Self.toggleHelp)
                .accessibilityValue(offInStep ?? offUntilPlay ?? "")
        }
    }

    /// The button with no tempo beside it, where the bar has no room for
    /// one: to VoiceOver and in its help tag it says the tempo and what to
    /// know of it, as the step's click to come at pause, which nothing
    /// else in the bar says; over a paused song whose click is on, its
    /// title, "Click at Play: about 92 BPM", says what "Off until Play"
    /// would, and the tempo.
    @ViewBuilder private var toggleInPlaceOfTheTempo: some View {
        if click.whyUnheard != nil {
            // Its name says it can't play: the value, the tempo alone.
            ClickUnheard(fit: .wordsWhereRoom, tryAgain: tryAgain)
                .accessibilityValue(metronome.settings.saidTempo)
        } else {
            toggleButton
                .help(offInStep ?? "\(tempoInFull). \(Self.toggleHelp)")
                .accessibilityValue(offInStep ?? tempoInFull)
        }
    }

    private static let toggleHelp = "Start or stop the click (⌘K)"

    /// No Click Sound, pressed: the click tried again, as ⌘K does.
    private func tryAgain() {
        click.startTryingAgain { openWindow(id: "metronome") }
    }

    /// Start or stop: an icon, like the transport beside it, filled while
    /// it clicks and outlined while it doesn't. No color of its own: an
    /// orange off read as on, or as a warning.
    private var toggleButton: some View {
        Button(
            click.isRunning ? "Stop the Click" : "Start the Click",
            systemImage: click.isRunning ? "metronome.fill" : "metronome"
        ) {
            click.toggle()
        }
        .labelStyle(.iconOnly)
        .fixedSize()
    }

    /// The tempo as the tempo's button says it, then what to know of it:
    /// "Click: 80 BPM", or "Click off: about 92 BPM. Following the band.
    /// Step's click at pause: 80 BPM".
    private var tempoInFull: String {
        guard let tempoNote else { return tempoSaid }
        return "\(tempoSaid). \(tempoNote)"
    }

    /// "Off until Play", over a paused song whose click is on, as the
    /// title says "Click at Play": the button says Start, as nothing is
    /// heard yet.
    private var offUntilPlay: String? {
        click.handOff == .songPaused(.on) ? "Off until Play" : nil
    }

    /// The click's tempo, named so it isn't read as the song's beside it,
    /// and saying when the click is off, opening the Metronome window for
    /// the rest. A button, not a pop-up menu, which assistive apps can't
    /// press.
    private func tempoButton(_ fit: TempoFit) -> some View {
        Button {
            openWindow(id: "metronome")
        } label: {
            ZStack {
                switch fit {
                case .steady:
                    Text(tempoSaidAtMost).hidden()
                    Text(tempoSaidWidest).hidden()
                case .short: Text(named(tempoAloneWidest)).hidden()
                case .number: Text(named(Self.widestNumber)).hidden()
                }
                Text(words(fit))
            }
        }
        .accessibilityLabel(tempoSaid)
        .monospacedDigit()
        .fixedSize()
        .help(tempoHelp)
        .accessibilityValue(tempoNote ?? "")
        .accessibilityHint("Opens the Metronome window")
    }

    /// " (-)": the Playback menu's key for a speed button, said only for
    /// the song in this window, which that menu acts on; never another
    /// window's, as the bar shows with no song of its own.
    private func speedKey(_ key: String) -> String {
        player == nil ? "" : " (\(key))"
    }

    /// "Click off: this step plays at 80 BPM", in a step with a tempo
    /// whose click is off, as the button says Start.
    private var offInStep: String? {
        click.handOff.stepTempoUnheard.map {
            "Click off: this step plays at \($0) BPM"
        }
    }

    /// The tempo, `fit` to the room: between − and + for the metronome's
    /// own click, as a step whose click is too fast is slowed here; alone
    /// for a song's, whose − and + go with Tap, the Playback menu's
    /// Slower and Faster doing the same.
    @ViewBuilder
    private func keptTempo(_ fit: TempoFit) -> some View {
        if songWhoseClickShows != nil {
            tempoButton(fit)
        } else {
            nudged { tempoButton(fit) }
        }
    }

    /// Slower, then `shown`, then Faster. Named for the click, apart from
    /// the song's speed's Slower and Faster; while the click is a song's,
    /// they are the Playback menu's Slower and Faster, the song's speed's,
    /// and named for the song, so VoiceOver never hears them as the
    /// metronome's.
    @ViewBuilder
    private func nudged<Shown: View>(@ViewBuilder _ shown: () -> Shown) -> some View {
        if let song = songWhoseClickShows {
            Button("Song Slower", systemImage: "minus") { song.nudgeSpeed(.slower) }
                .labelStyle(.evenIcon)
                .help("Play the song slower, and its click with it" + speedKey("-"))
                .disabled(song.isShowingTempo || !song.canNudgeSpeed(.slower))
            shown()
            Button("Song Faster", systemImage: "plus") { song.nudgeSpeed(.faster) }
                .labelStyle(.evenIcon)
                .help("Play the song faster, and its click with it" + speedKey("="))
                .disabled(song.isShowingTempo || !song.canNudgeSpeed(.faster))
        } else {
            @Bindable var metronome = metronome
            PlusMinus(
                names: .init(
                    fewer: "Click Slower", more: "Click Faster",
                    fewerHelp: metronome.settings.nudgeHelp(by: -5) + " (⌃⌘↓)",
                    moreHelp: metronome.settings.nudgeHelp(by: 5) + " (⌃⌘↑)"),
                value: $metronome.steppedTempo, range: MetronomeSettings.tempoRange, step: 5,
                valueSaid: metronome.settings.saidTempo, shown: shown)
        }
    }
}

// The tempo's words, each form's and the widest any tempo takes.
extension ClickControls {
    /// The tempo's words as `fit` says it: whole, alone, or the number.
    private func words(_ fit: TempoFit) -> String {
        switch fit {
        case .steady: tempoSaid
        case .short: named(tempoAlone)
        case .number: named("\(Int(metronome.settings.tempoBPM.rounded()))")
        }
    }

    /// `tempo` named for the click, "Click 100 BPM" or "Click 100", where
    /// the display beside it shows the song's own tempo, another number:
    /// two tempos side by side with no name read as one song's two.
    private func named(_ tempo: String) -> String {
        besideTheSongsTempo ? "Click \(tempo)" : tempo
    }

    /// Whether the display shows the open song's tempo while the click is
    /// the metronome's, at a tempo of its own: neither the song's own
    /// click, which follows the band, nor a step's, which the display
    /// shows.
    private var besideTheSongsTempo: Bool {
        player != nil && songWhoseClickShows == nil && metronome.stepTempoBPM == nil
    }

    /// The fastest tempo's number, as wide as any tempo's, which the
    /// number alone is as wide as.
    private static let widestNumber = "\(Int(MetronomeSettings.tempoRange.upperBound))"

    /// The tempo's help: what the song's own click's title leaves out, or
    /// that the metronome follows the song's speed, then what it opens.
    private var tempoHelp: String {
        if let song = songWhoseClickShows {
            return "\(click.songsClickNote(song)). Open the Metronome window. Clicking twice a "
                + "beat, or on every other? Correct the tempo in Song Tempo… (⌥⌘B)"
        }
        guard let followingLine else { return "Open the Metronome window" }
        return "\(followingLine). Open the Metronome window"
    }

    /// "Click: 92 BPM", "Click off: 92 BPM", "No click sound: 92 BPM"
    /// while it can't play, or the song's own click as
    /// ``Click/songsClickTitle(_:)`` says it.
    private var tempoSaid: String {
        if let song = songWhoseClickShows { return click.songsClickTitle(song) }
        let tempo = metronome.settings.saidTempo
        if click.whyUnheard != nil { return "\(Self.unheard): \(tempo)" }
        return metronome.isRunning ? "Click: \(tempo)" : "Click off: \(tempo)"
    }

    /// The tempo's name while the click can't play, as No Click Sound
    /// says it.
    private static let unheard = "No click sound"

    /// The tempo alone, "80 BPM" or a song's click's "about 92 BPM", where
    /// the bar has no room for whether it's off: the button beside it
    /// shows that, and VoiceOver hears it all.
    private var tempoAlone: String {
        songWhoseClickShows?.aboutClickTempo ?? metronome.settings.saidTempo
    }

    /// The tempo's longest wording as the click starts and stops at this
    /// tempo, which a steady tempo is at least as wide as: "Click off: 92
    /// BPM", or a song's own click's "Click at Play: about 92 BPM".
    private var tempoSaidAtMost: String {
        if let song = songWhoseClickShows { return "Click at Play: " + song.aboutClickTempo }
        if click.whyUnheard != nil { return "\(Self.unheard): \(metronome.settings.saidTempo)" }
        return "Click off: \(metronome.settings.saidTempo)"
    }

    /// That wording with three digits, as wide as any tempo's: "Click
    /// off: 240 BPM", so the button doesn't grow from 99 to 100.
    private var tempoSaidWidest: String {
        let widest = "\(Int(MetronomeSettings.tempoRange.upperBound)) BPM"
        if songWhoseClickShows != nil { return "Click at Play: about \(widest)" }
        return click.whyUnheard == nil ? "Click off: \(widest)" : "\(Self.unheard): \(widest)"
    }

    /// The tempo alone with three digits: "240 BPM", or a song's click's
    /// "about 240 BPM".
    private var tempoAloneWidest: String {
        let widest = "\(Int(MetronomeSettings.tempoRange.upperBound)) BPM"
        return songWhoseClickShows == nil ? widest : "about \(widest)"
    }
}

extension ClickControls {
    /// Whether a step's own tempo shows, between − and +.
    enum StepsTempo {
        /// Between − and + on every step, the step's title cut first
        /// where the bar has no other room.
        case kept
        /// The click's button in its place on every step, where the
        /// window is too narrow for the tempo even with the title cut.
        case given
    }
}

extension MetronomeSettings {
    /// "23 BPM, twice a beat": the tempo, kept true, and how the click
    /// spaces it where a click a beat would be too far apart or too close
    /// (``spacing``).
    var saidTempo: String {
        let bpm = "\(Int(tempoBPM.rounded())) BPM"
        return switch spacing {
        case .asSet: bpm
        // Not "in eighths": in 6/8 a beat is a dotted quarter.
        case .twiceABeat: bpm + ", twice a beat"
        case .threeTimesABeat: bpm + ", three times a beat"
        case .everyOtherBeat: bpm + ", every other beat"
        }
    }
}

/// The bar's beat lights, the song's own click's or the metronome's, lit
/// as each clicks: a view of its own, which alone reads the beat, so a
/// new beat, a few times a second, draws the lights again and not the
/// click's controls around them.
private struct ClickLights: View {
    /// The beats in a bar of the song whose own click shows; nil while
    /// the metronome's shows.
    let songBar: Int?
    let songBeat: ShownBeat
    @Environment(MetronomeModel.self) private var metronome

    var body: some View {
        if let songBar {
            BeatLights(songBar: songBar, beat: songBeat.beat)
        } else {
            BeatLights(
                settings: metronome.settings, beat: metronome.isRunning ? metronome.beat : nil)
        }
    }
}

/// A light a beat, which beat of the bar just clicked, the Metronome
/// window's lights drawn small, with a gap between the bar's groups.
private struct BeatLights: View {
    /// Each beat's emphasis, in order.
    let emphases: [BeatEmphasis]
    /// The beats after the first that start a group.
    let groupStarts: Set<Int>
    let beat: Int?

    var body: some View {
        // Laid out unlit: a light's stroke changes as it lights, which,
        // a few times a second, would lay the whole bar out again.
        lights(lit: beat)
            .laidOut(as: lights(lit: nil))
            .accessibilityHidden(true)
    }

    private func lights(lit: Int?) -> some View {
        HStack(spacing: 4) {
            ForEach(emphases.indices, id: \.self) { index in
                BeatLight(emphasis: emphases[index], isLit: lit == index, normal: 8)
                    .padding(.leading, groupStarts.contains(index) ? 4 : 0)
            }
        }
    }
}

extension BeatLights {
    /// The metronome's bar, as `settings` accent and group it.
    init(settings: MetronomeSettings, beat: Int?) {
        self.init(
            emphases: (0..<settings.beatsPerBar).map(settings.emphasis(ofBeat:)),
            groupStarts: Set(settings.beatGroups.dropFirst().map(\.lowerBound)), beat: beat)
    }

    /// A song's click's bar of `beats`, its first accented, as it plays.
    init(songBar beats: Int, beat: Int?) {
        self.init(
            emphases: (0..<beats).map { $0 == 0 ? .accent : .normal }, groupStarts: [], beat: beat)
    }
}

/// The click as the bar holds it, `width` wide, a step's tempo kept or
/// given up as the window's width sets (`stepsTempo`).
@MainActor
private func clickPreview(
    player: PlayerModel? = nil, metronome: MetronomeModel, width: CGFloat = 720,
    stepsTempo: ClickControls.StepsTempo = .kept
) -> some View {
    ClickControls(player: player, stepsTempo: stepsTempo)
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
/// click's level saves into a folder of its own, `preview`'s, as a
/// folder shared with a preview rendered alongside is emptied under it.
@MainActor
private func songWithBeats(clicking on: Bool, for preview: String) -> PlayerModel {
    let player = PlayerModel.preview(withFilesIn: "Click Controls, \(preview)")
    player.beatSearch = .found
    player.foundBeatsBPM = player.song.tempo.bpm
    if on { Click.setSongsClick(on: true, of: player, beside: MetronomeModel(offline: true)) }
    return player
}

#Preview("Off") {
    clickPreview(metronome: MetronomeModel(offline: true))
}

#Preview("Couldn't reach the speakers, light and dark") {
    let unheard = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
    VStack(alignment: .leading, spacing: 0) {
        clickPreview(metronome: unheard)
        clickPreview(metronome: unheard)
            .background(.background)
            .environment(\.colorScheme, .dark)
    }
}

#Preview("Couldn't reach the speakers, narrowing to the sign alone") {
    let unheard = MetronomeModel(makePlayer: { throw MetronomePlayer.Failure.noOutput })
    VStack(alignment: .leading, spacing: 0) {
        clickPreview(metronome: unheard, width: 420)
        clickPreview(metronome: unheard, width: 215)
        clickPreview(metronome: unheard, width: 160, stepsTempo: .given)
        clickPreview(metronome: unheard, width: 40, stepsTempo: .given)
    }
}

#Preview("A step's click, off") {
    clickPreview(metronome: stepClickOff())
}

#Preview("A step's click, clicking at the step's tempo") {
    clickPreview(metronome: stepClicking())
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

#Preview("Clicking at a quarter of a 92 BPM song, twice a beat") {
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
    clickPreview(
        player: songWithBeats(clicking: false, for: "song's beats, off"),
        metronome: MetronomeModel(offline: true))
}

#Preview("A paused song's click, on for when it plays") {
    clickPreview(
        player: songWithBeats(clicking: true, for: "on for when it plays"),
        metronome: MetronomeModel(offline: true))
}

#Preview("A paused song's click played on, as ⌘K starts it") {
    let metronome = MetronomeModel(offline: true)
    let player = songWithBeats(clicking: false, for: "played on")
    Click(metronome: metronome, focused: player).toggle()
    return clickPreview(player: player, metronome: metronome)
}

#Preview("A song without found beats, clicked at its tempo") {
    let metronome = MetronomeModel(offline: true)
    let player = PlayerModel.preview(withFilesIn: "Click Controls, without found beats")
    player.beatSearch = .noneFound
    Click(metronome: metronome, focused: player).toggle()
    return clickPreview(player: player, metronome: metronome)
}

/// A song without found beats, slowed to 75%, its click started by ⌘K
/// and following its speed: "Click: 69 BPM".
@MainActor
private func songFollowed(for preview: String) -> (PlayerModel, MetronomeModel) {
    let metronome = MetronomeModel(offline: true)
    let player = PlayerModel.preview(withFilesIn: "Click Controls, \(preview)")
    player.beatSearch = .noneFound
    metronome.open(player)
    Click(metronome: metronome, focused: player).toggle()
    player.speed = 0.75
    return (player, metronome)
}

#Preview("A song without found beats slowed to 75%, its speed followed") {
    let (player, metronome) = songFollowed(for: "speed followed")
    return clickPreview(player: player, metronome: metronome)
}

#Preview("A song without found beats, followed no more after Click Faster") {
    let (player, metronome) = songFollowed(for: "followed no more")
    metronome.nudge(5)
    return clickPreview(player: player, metronome: metronome)
}

#Preview("A step's own tempo beside a song with beats, clicking") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return clickPreview(
        player: songWithBeats(clicking: true, for: "step's tempo, clicking"), metronome: metronome)
}

#Preview("A step's own tempo beside a song with beats, off") {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    metronome.toggle()
    return clickPreview(
        player: songWithBeats(clicking: true, for: "step's tempo, off"), metronome: metronome)
}

/// A metronome in a step at 80 BPM, clicking, as a step starts it.
@MainActor
private func stepClicking() -> MetronomeModel {
    let metronome = MetronomeModel(offline: true)
    metronome.sessionStepBegan(tempo: 80)
    return metronome
}

/// A metronome in a step at 80 BPM, its click stopped.
@MainActor
private func stepClickOff() -> MetronomeModel {
    let metronome = stepClicking()
    metronome.toggle()
    return metronome
}

#Preview("As wide as its words at this tempo, off and on, + in one place") {
    VStack(alignment: .leading, spacing: 0) {
        clickPreview(metronome: stepClickOff(), width: 330)
        clickPreview(metronome: stepClicking(), width: 330)
    }
}

#Preview("Narrow: the tempo short, between − and +") {
    clickPreview(metronome: stepClickOff(), width: 215)
}

#Preview("Narrower: the number alone, between − and +") {
    clickPreview(metronome: stepClickOff(), width: 200)
}

#Preview("Narrowest: the button alone, the window too narrow for the step's tempo") {
    clickPreview(metronome: stepClickOff(), width: 40, stepsTempo: .given)
}

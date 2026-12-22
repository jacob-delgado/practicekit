import AudioEngine
import Library
import Practice
import PracticeVocabulary
import SwiftUI
import Theory

/// The song's controls under the waveform: speed, its tempo, key,
/// recording, the click on its beats, and how rigs change.
struct PlayerControls: View {
    @Bindable var model: PlayerModel
    /// The click beside the song, through which its own click goes on and
    /// off, so it never plays beside the metronome; a preview with none
    /// leaves the switch as it is.
    @Environment(MetronomeModel.self) private var metronome: MetronomeModel?

    var body: some View {
        // The speed beside its slider where they fit, else under it, and
        // the capo Key offers beside Key where it fits, else under it, as
        // beside a session's steps on a small screen: wider than its pane,
        // the player was cut off at both sides. Chosen here, not in the
        // grid, which asks its cells how wide they'd like to be, and sizes
        // a row across two columns by a narrower width than it places it
        // at: chosen in Key's cell, the offer opened a blank band above
        // Key and squeezed its value.
        ViewThatFits(in: .horizontal) {
            grid(.besideTheSlider, capoOffer: .besideKey)
            grid(.besideTheSlider, capoOffer: .underKey)
            grid(.underTheSlider, capoOffer: .underKey)
        }
    }

    /// Where the speed shows: "100% · about 92 BPM".
    private enum SpeedPlace {
        case besideTheSlider
        case underTheSlider
    }

    /// Where the capo Key offers after a shift shows.
    private enum CapoOfferPlace {
        case besideKey
        case underKey
    }

    private func grid(_ speedPlace: SpeedPlace, capoOffer: CapoOfferPlace) -> some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            speedRow(speedPlace)
            songRows(capoOffer: capoOffer)
            switch model.beatSearch {
            case .found: clickRows
            case .noneFound: noBeatsRow
            case .underWay: EmptyView()
            }
            // Only once a section has a rig: before that, choosing how rigs
            // change means nothing to a person without a rig set up.
            if model.anySectionRig {
                GridRow {
                    Text("Rig changes").fontWeight(.medium)
                    Picker("Rig changes", selection: $model.rigSwitching) {
                        Text("By Section").tag(SectionRigs.RigSwitching.bySection)
                        Text("With My Pedal").tag(SectionRigs.RigSwitching.withPedal)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .help(
                        "Change to a section's rig as the song reaches it, or only when you press your pedal"
                    )
                }
            }
        }
    }

    private func speedRow(_ speedPlace: SpeedPlace) -> some View {
        GridRow {
            // The widest label sets the column, so it doesn't jump as
            // the click's rows come and go.
            ZStack(alignment: .leading) {
                Text("Beats in a bar").fontWeight(.medium).hidden()
                    .accessibilityHidden(true)
                Text("Speed").fontWeight(.medium)
            }
            switch speedPlace {
            case .besideTheSlider:
                speedSlider
                // Room for "100% · about 184 BPM", so the slider keeps
                // its length as the numbers change. Free to widen, as the
                // click's row below, spanning both columns, makes it: the
                // grid shares out its width the same before the song's
                // beats are found as after, so nothing below moves then.
                speedNow.frame(minWidth: 150, maxWidth: .infinity, alignment: .leading)
            case .underTheSlider:
                VStack(alignment: .leading, spacing: 4) {
                    speedSlider
                    speedNow
                }
                .gridCellColumns(2)
            }
        }
    }

    /// Its tempo, key, tuning and recording.
    @ViewBuilder private func songRows(capoOffer: CapoOfferPlace) -> some View {
        // Tempo and Key across both columns, as the speed: in the first
        // alone, their lines wrapped beside a session's steps.
        GridRow {
            Text("Tempo").fontWeight(.medium)
            tempo.gridCellColumns(2)
        }
        GridRow(alignment: .firstTextBaseline) {
            Text("Key").fontWeight(.medium)
            key(capoOffer: capoOffer).gridCellColumns(2)
        }
        GridRow {
            Text("Tuning").fontWeight(.medium)
            Button(tuningLabel) { model.isShowingTuning = true }
                .accessibilityLabel("Tuning and capo: \(tuningLabel)")
        }
        GridRow {
            Text("Record").fontWeight(.medium)
            Button(
                model.isRecording ? "Stop Recording" : "Record",
                systemImage: model.isRecording ? "stop.circle.fill" : "record.circle"
            ) {
                model.toggleRecording()
            }
            .tint(.red)
            // Left enabled, so R says why and what to do.
            .help(
                model.practicing == nil
                    ? "Recording needs someone practicing (R)" : "Record yourself playing along (R)"
            )
        }
    }

    /// Why there's no click on the song, and the click there is instead.
    private var noBeatsRow: some View {
        GridRow(alignment: .firstTextBaseline) {
            Text("Click").fontWeight(.medium)
            Text(
                model.song.tempo.fullSpeedBPM == nil
                    ? "The drums have no steady beat to click on. ⌘K starts the metronome."
                    : "The drums have no steady beat to click on. ⌘K starts the metronome at the song's tempo."
            )
            .fixedSize(horizontal: false, vertical: true)
            .gridCellColumns(2)
        }
    }

    /// The click's rows, once the song's beats are found: wrapping where
    /// they don't fit, as beside a session's steps on a small screen, each
    /// label lined up with its first line.
    @ViewBuilder private var clickRows: some View {
        GridRow(alignment: .firstTextBaseline) {
            Text("Click").fontWeight(.medium)
            FlowLayout(spacing: 16) {
                // Says "Click" itself, as the box reads alone.
                Toggle(
                    "Click along with the band",
                    isOn: Binding(
                        get: { model.songClick.isOn },
                        set: { on in
                            guard let metronome else { return }
                            Click.setSongsClick(on: on, of: model, beside: metronome)
                        })
                )
                .help(
                    "Clicking twice a beat, or on every other? Correct the tempo in "
                        + "Song Tempo… (⌥⌘B)")
                // Its own words, in the text's color: dimmed, it read as
                // part of the switch, or disabled.
                if let caveat = model.clickTempoCaveat { Text(caveat) }
                if model.songClick.isOn { clickVolume }
            }
            .gridCellColumns(2)
        }
        if model.songClick.isOn {
            GridRow(alignment: .firstTextBaseline) {
                Text("Beats in a bar").fontWeight(.medium)
                FlowLayout(spacing: 16) {
                    Picker("Beats in a bar", selection: $model.beatsPerBar) {
                        ForEach([2, 3, 4, 6], id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    Button("Move Accent") { model.moveAccent() }
                        .fixedSize()
                        .help(
                            "Move the accent to the next click, so it falls on each "
                                + "bar's first beat"
                        )
                        .accessibilityValue(accentPlace)
                    // Paused, a move shows only here.
                    Text(accentPlace).monospacedDigit()
                }
                .gridCellColumns(2)
            }
            if let countingCaption {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    // Primary: the secondary gray fails the contrast
                    // audit at body size.
                    Text(countingCaption)
                        .fixedSize(horizontal: false, vertical: true)
                        .gridCellColumns(2)
                }
            }
        }
    }
}

extension PlayerControls {
    /// A whole BPM a stop when the tempo is known, so any tempo goal and
    /// full speed are on it: rounded as it moves, since a step of 1 draws
    /// a tick mark for each of ninety tempos. 5% a stop when it isn't.
    @ViewBuilder fileprivate var speedSlider: some View {
        Group {
            if let fullSpeed = model.song.tempo.fullSpeedBPM, fullSpeed > 0 {
                let tempos = SongSettings.tempoRange(fullSpeedBPM: fullSpeed)
                Slider(
                    value: Binding(
                        get: { model.speed * Double(fullSpeed) },
                        set: { model.speed = $0.rounded() / Double(fullSpeed) }),
                    in: Double(tempos.lowerBound)...Double(tempos.upperBound))
            } else {
                Slider(value: $model.speed, in: SongSettings.speedRange, step: 0.05)
            }
        }
        .accessibilityLabel("Speed")
        .accessibilityValue(speedSpoken)
    }

    /// "95 percent, 114 BPM".
    private var speedSpoken: String {
        let percent = "\(Int((model.speed * 100).rounded())) percent"
        return tempoAtSpeed.map { "\(percent), \($0)" } ?? percent
    }

    /// "85% · about 78 BPM": the speed, and the tempo it plays the song at.
    fileprivate var speedNow: some View {
        HStack(spacing: 4) {
            Text("\(Int((model.speed * 100).rounded()))%")
            if let tempoAtSpeed {
                Text("·").accessibilityHidden(true)
                Text(tempoAtSpeed)
            }
        }
        .monospacedDigit()
    }

    /// "92 BPM", the tempo the speed plays the song at, "about" while the
    /// tempo is estimated; nil with no tempo.
    fileprivate var tempoAtSpeed: String? {
        guard let playing = model.playingTempoBPM else { return nil }
        return model.tempoCertainty.said(playing)
    }

    /// Key, and after a shift, the capo that makes the new key easier
    /// than the person's does, or taking it off where the key's own
    /// shapes are easier: said here, not only in the Tuning sheet, at
    /// `capoOffer`. Key's value is never cut short: the sentence wraps
    /// instead, under Key. Key's buttons keep their place in the view
    /// as the offer comes, goes or changes, so pressing Raise Key or
    /// Lower Key leaves them focused; a change of the grid chosen
    /// (``body``) still builds them again.
    @ViewBuilder private func key(capoOffer: CapoOfferPlace) -> some View {
        let shift = PlusMinus(
            "Key", value: $model.keyShift, in: KeyShift.playable,
            names: .init(fewer: "Lower Key", more: "Raise Key"),
            text: model.heardKey.shown, spoken: model.heardKey.spoken, minWidth: 80
        )
        .fixedSize()
        switch capoOffer {
        case .besideKey:
            HStack(spacing: 12) {
                shift
                if let capo = model.capoForTheKey {
                    capoSaid(capo)
                    useCapo(capo)
                }
            }
            .fixedSize()
        case .underKey:
            VStack(alignment: .leading, spacing: 6) {
                shift
                if let capo = model.capoForTheKey {
                    capoSaid(capo).fixedSize(horizontal: false, vertical: true)
                    useCapo(capo)
                }
            }
        }
    }

    /// "Or capo 1 and play Am shapes", "Or play G shapes with no capo".
    private func capoSaid(_ capo: (fret: Int, shapes: String)) -> Text {
        Text(
            capo.fret == 0
                ? "Or play \(capo.shapes) shapes with no capo"
                : "Or capo \(capo.fret) and play \(capo.shapes) shapes")
    }

    /// Use Capo 1, or Take Capo Off.
    private func useCapo(_ capo: (fret: Int, shapes: String)) -> some View {
        Button(PlayerModel.capoAction(capo.fret)) { model.yourCapo = capo.fret }
            .fixedSize()
    }

    /// The song's tempo, its full speed, and the way to Song Tempo: to
    /// check an estimate by ear, change a tempo, or set one never found.
    /// The button's title is never cut short: where the line and it don't
    /// fit side by side, it goes under the line.
    fileprivate var tempo: some View {
        let line = model.tempoLine ?? "Not found"
        let text = Text(line)
            .accessibilityLabel("Song Tempo")
            .accessibilityValue(line)
        let button = Button(tempoAction.title) { model.isShowingTempo = true }
            .help(tempoAction.help + " (⌥⌘B)")
            .fixedSize()
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                text
                button
            }
            VStack(alignment: .leading, spacing: 6) {
                text.fixedSize(horizontal: false, vertical: true)
                button
            }
        }
    }

    private var tempoAction: (title: String, help: String) {
        guard model.song.tempo.bpm != nil else {
            return ("Set Tempo…", "Tap along or type the song's tempo")
        }
        guard model.isTempoEstimated else {
            return ("Change Tempo…", "Correct the song's tempo, its full speed")
        }
        return ("Check Tempo…", "Hear the tempo found against the song, then keep or correct it")
    }

    /// How to count the click when it doesn't click every beat found: on
    /// every third, dotted beats, a player who reads 6/8 on a tab and picks
    /// 6 would hear an accent every third bar; split in three, a waltz
    /// found once a bar has three clicks to it. Nil otherwise.
    fileprivate var countingCaption: String? {
        switch model.clickGrid {
        case .thinned(every: 3, from: _):
            "Count the clicks, not the quick notes between them: usually 4 a bar, or 2 in a "
                + "song in 6/8."
        case .split(into: 3):
            [3, 6].contains(model.beatsPerBar)
                ? "Count the clicks: a waltz has 3 a bar."
                : "Count the clicks: a waltz has 3 a bar, so choose 3."
        default: nil
        }
    }

    /// "Accent on click 2 of 4": where Move Accent has put the accent,
    /// counting from the first click played.
    fileprivate var accentPlace: String {
        "Accent on click \(model.bar.accentPlace) of \(model.bar.beats)"
    }

    /// The click's volume, beside it, between a quiet and a loud speaker.
    fileprivate var clickVolume: some View {
        @Bindable var songClick = model.songClick
        return HStack(spacing: 6) {
            Image(systemName: "speaker.fill").accessibilityHidden(true)
            Slider(value: $songClick.level, in: SongClickSetting.levels)
                .frame(minWidth: 100, maxWidth: 160)
                .accessibilityLabel("Click volume")
            Image(systemName: "speaker.wave.3.fill").accessibilityHidden(true)
        }
        .foregroundStyle(.secondary)
    }

    /// "Standard", or the recording's tuning and capo: "E♭ standard (half
    /// step down), capo 2".
    fileprivate var tuningLabel: String {
        let tuning = model.songTuning
        let capo = tuning.recordedCapo > 0 ? ", capo \(tuning.recordedCapo)" : ""
        return tuning.tuning.name + capo
    }
}

#Preview("A song just opened") {
    PlayerControls(model: .preview(sections: []))
        .frame(width: 720)
        .padding()
}

#Preview("A song in G, up two to A, slowed") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(7), mode: .ionian)
    model.keyShift = .up(2)
    model.speed = 0.85
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Key up into B♭, its capo under Key beside a session's steps") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(9), mode: .aeolian)
    model.keyShift = .up(1)
    return PlayerControls(model: model)
        .frame(width: 340)
        .padding()
}

#Preview("A song in F behind capo 2, Key up two onto G, beside a session's steps") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(5), mode: .ionian)
    model.yourCapo = 2
    model.keyShift = .up(2)
    return PlayerControls(model: model)
        .frame(width: 340)
        .padding()
}

#Preview("A song in A behind capo 2, Key down two onto G: take the capo off") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(9), mode: .ionian)
    model.yourCapo = 2
    model.keyShift = .down(2)
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("A tempo confirmed") {
    PlayerControls(model: .preview(PreviewLibrary.confirmedTempoSong, sections: []))
        .frame(width: 720)
        .padding()
}

#Preview("No beats found in the drums") {
    let model = PlayerModel.preview()
    model.beatSearch = .noneFound
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("No tempo found") {
    PlayerControls(model: .preview(PreviewLibrary.noTempoSong, sections: []))
        .frame(width: 720)
        .padding()
}

#Preview("Recording, beats found, with sections") {
    let model = PlayerModel.preview(playback: .playing(.take(.playing(0))))
    model.beatSearch = .found
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

/// The sample song with its beats found at `foundBPM` and its click on,
/// saving into a folder of its own named `name`.
@MainActor
private func clicking(foundBPM: Double, savingIn name: String) -> PlayerModel {
    let model = PlayerModel.preview(withFilesIn: name)
    model.beatSearch = .found
    model.foundBeatsBPM = foundBPM
    Click.setSongsClick(on: true, of: model, beside: MetronomeModel(offline: true))
    return model
}

/// `model`'s song with its tempo confirmed, so the click plays a share
/// of the beats found.
@MainActor
private func confirmingTempo(of model: PlayerModel) {
    let song = model.song
    model.song = song.setting(\.tempo, to: song.tempo.confirming())
}

#Preview("The click on, its accent moved") {
    let model = clicking(foundBPM: 92, savingIn: "Player Controls Accent")
    model.moveAccent()
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("The click on every third beat found") {
    let model = clicking(foundBPM: 276, savingIn: "Player Controls Thirds")
    // Confirmed at 92, a third of the beats found, so the click thins them.
    confirmingTempo(of: model)
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("A waltz found once a bar: the click split in three") {
    let model = clicking(foundBPM: 30.7, savingIn: "Player Controls Waltz")
    // Confirmed at 92, three times the bars found, so the click splits them.
    confirmingTempo(of: model)
    return PlayerControls(model: model)
        .frame(width: 720)
        .padding()
}

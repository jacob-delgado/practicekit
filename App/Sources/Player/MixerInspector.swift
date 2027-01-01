import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI
import Tuner

/// The stems' faders, then each stem's Mute, Solo and speaker, in the
/// Inspector (HIG: "Inspectors").
struct MixerInspector: View {
    /// The narrowest the mixer's column goes, as a person drags it.
    static let minimumWidth: CGFloat = 260
    /// The width the mixer's column opens at.
    static let idealWidth: CGFloat = 300
    /// The widest a person drags it: the session's window keeps room for
    /// it this wide, so a mixer dragged wider never squeezes the player
    /// under its floor (``RoomForTheSessionsMixer``).
    static let maximumWidth: CGFloat = 360

    @Bindable var model: PlayerModel

    var body: some View {
        Form {
            #if DEBUG
                if UITestFaintText.isAsked {
                    Section { UITestFaintText(words: UITestFaintText.wordsInTheInspector) }
                }
            #endif
            // First: playing the part yourself is what a guitarist opens
            // the mixer for, and finding Guitar & Other's Mute took a
            // knowledge of stems.
            Section {
                Toggle(
                    "No guitar",
                    isOn: Binding(
                        get: { model.guitarIsOff },
                        set: { $0 ? model.turnGuitarOff() : model.bringGuitarBack() })
                )
                // The switch's own name, as Mute's is: a form's switch
                // otherwise leaves its title in a text beside it.
                .accessibilityLabel("No guitar")
            } footer: {
                Text(noGuitarFooter).foregroundStyle(.primary)
            }
            // While a session's step brings the band back for a test, the
            // strips show the band as heard; a change ends that, for the
            // person's own mix. Guitar & Other shows its own strip, a solo
            // saved too, to take off, though the run plays the band.
            // The four faders together, in the stems' order, each named by
            // its part: at the window's least height every one shows,
            // Guitar & Other's among them, where a strip each left two
            // below the fold.
            Section {
                ForEach(Stem.allCases, id: \.self) { stem in
                    StemFader(stem: stem, settings: strip(stem))
                }
            } header: {
                Self.header("Volume")
            } footer: {
                if model.testSetUpHeld.holdsTheGuitarOff {
                    Text("The guitar is off for this run.").foregroundStyle(.primary)
                }
            }
            ForEach(Stem.allCases, id: \.self) { stem in
                Section {
                    // Each holds only its own value, so a fader dragged
                    // above, which changes the strip many times a second,
                    // leaves them alone: bound to the whole strip, each
                    // was updated at every step, and the speaker's
                    // segmented control laid the form out again.
                    let settings = model.mixerStrips[stem]
                    MuteSwitch(stem: stem, isOn: settings.isMuted, model: model).equatable()
                    SoloSwitch(stem: stem, isOn: settings.isSoloed, model: model).equatable()
                    SpeakerPicker(stem: stem, placement: settings.placement, model: model)
                        .equatable()
                } header: {
                    Self.header(stem.displayName)
                }
            }
            // Radio buttons, not segments: five choices in words don't fit
            // the inspector's width as segments, and a pop-up fails the
            // audit.
            // Not "Hear Only": Solo above already means hearing only a part.
            Section {
                Picker("Pick out a range", selection: $model.focus) {
                    Text("Everything").tag(FocusBand?.none)
                    ForEach(FocusBand.allCases, id: \.self) { band in
                        Text("\(band.title): \(band.heard)").tag(FocusBand?.some(band))
                            .help(band.hertz)
                    }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
            } header: {
                Self.header("Pick Out a Range")
            } footer: {
                Text(
                    "Filters what the faders let through. To pick out the guitar, solo Guitar & Other first."
                )
                .foregroundStyle(.primary)
            }
            Section {
                Toggle(isOn: $model.correctsTuning) {
                    Text("Match Your Tuner")
                    // The system draws a switch's second line small and
                    // gray, which fails contrast.
                    Text(tuningWords).font(.body).foregroundStyle(.primary)
                }
                .accessibilityLabel("Match Your Tuner")
                // The label set above drops the second line; VoiceOver
                // hears it here.
                .accessibilityHint(tuningWords)
            } header: {
                Self.header("Tuning")
            }
        }
        .formStyle(.grouped)
        // Sized by its column, never by its rows, for the same reason as the
        // player beside it.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }

    /// `stem`'s strip, its changes the person's own.
    private func strip(_ stem: Stem) -> Binding<StemSettings> {
        Binding(get: { model.mixerStrips[stem] }, set: { model.changeStrip(stem, to: $0) })
    }

    /// What No guitar turns off, and while a session's step brings the
    /// band back for a test, what of the person's own mix that changes.
    private var noGuitarFooter: String {
        let off =
            "Turns off Guitar & Other, so you can play the part yourself. " + Stem.noGuitarSaid
        guard let band = model.bandBroughtBack else { return off }
        return off + " For this run only: \(band). Your own mix plays after it."
    }

    /// How far the recording is from A = 440 Hz, as a tuner says it: "23
    /// cents sharp", in tune within a tuner's 3 cents, and the pitch it's
    /// pulled to when the tuner's isn't 440 Hz.
    private var tuningWords: String {
        guard let offset = model.song.tuningOffset else {
            return "Its tuning hasn't been measured yet, so there's nothing to match."
        }
        let recording = RecordingPitch(offset: offset)
        let pitch = model.tunersA
        let recorded = "It was recorded \(recording.said)."
        if !pitch.isStandard {
            return "\(recorded) On, it plays in tune with your tuner, at "
                + "A\u{00A0}=\u{00A0}\(pitch.shownHertz)\u{00A0}Hz."
        }
        return recording.isInTune
            ? recorded : "\(recorded) On, it plays in tune with a guitar tuned by a tuner."
    }
}

/// A stem's fader, its part's name above it, so the four line up the
/// inspector's whole width, and the level beside it.
private struct StemFader: View {
    let stem: Stem
    @Binding var settings: StemSettings

    private var name: String { stem.displayName }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).accessibilityHidden(true)
            // The level beside it, "Off" at zero: at 3% a part still
            // sounds.
            HStack {
                Slider(value: $settings.volume, in: 0...1) {
                    Text("\(name) volume")
                }
                .labelsHidden()
                .accessibilityValue(level)
                Text(level).monospacedDigit().frame(minWidth: 34, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
    }

    private var level: String {
        settings.volume == 0 ? "Off" : "\(settings.percentShown)%"
    }
}

/// A strip's Mute. Holds only its value, its stem and the model, and
/// makes its binding as it is drawn: a binding held would differ at
/// every step of a fader's drag.
private struct MuteSwitch: View, Equatable {
    let stem: Stem
    let isOn: Bool
    let model: PlayerModel

    var body: some View {
        Toggle("Mute", isOn: model.stripBinding(stem, \.isMuted, showing: isOn))
            .accessibilityLabel("Mute \(stem.displayName)")
            .help("Silences \(stem.holds)")
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stem == rhs.stem && lhs.isOn == rhs.isOn && lhs.model === rhs.model
    }
}

extension MixerInspector {
    /// A section's header, drawn primary: the grouped form's own gray
    /// measures about 3.1:1, under WCAG's 4.5:1, as its footers do.
    fileprivate static func header(_ title: String) -> some View {
        Text(title).foregroundStyle(.primary)
    }
}

/// A strip's Solo, held apart as Mute is.
private struct SoloSwitch: View, Equatable {
    let stem: Stem
    let isOn: Bool
    let model: PlayerModel

    var body: some View {
        // "Solo", every mixer's word, can read as a song's part named
        // Solo; the help and VoiceOver say what it does, for the
        // instrument it solos, and that two parts set to Solo both play.
        Toggle("Solo", isOn: model.stripBinding(stem, \.isSoloed, showing: isOn))
            .accessibilityLabel("Solo \(stem.displayName)")
            .accessibilityHint("Hear only \(stem.displayName).")
            .help("Hear only \(stem.displayName), and any other part set to Solo")
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stem == rhs.stem && lhs.isOn == rhs.isOn && lhs.model === rhs.model
    }
}

/// A strip's speaker, held apart as Mute is: updating its segmented
/// control lays the whole form out again.
private struct SpeakerPicker: View, Equatable {
    let stem: Stem
    let placement: Placement
    let model: PlayerModel

    var body: some View {
        Picker("Speaker", selection: model.stripBinding(stem, \.placement, showing: placement)) {
            Text("Left").tag(Placement.left)
            Text("Center").tag(Placement.center)
            Text("Right").tag(Placement.right)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("\(stem.displayName) speaker")
    }

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.stem == rhs.stem && lhs.placement == rhs.placement && lhs.model === rhs.model
    }
}

extension PlayerModel {
    /// A binding to one control of `stem`'s strip that shows `shown`, the
    /// value its view holds, and changes only that control, keeping the
    /// rest of the strip as it is now.
    fileprivate func stripBinding<Value>(
        _ stem: Stem, _ control: WritableKeyPath<StemSettings, Value>, showing shown: Value
    ) -> Binding<Value> {
        Binding(
            get: { shown },
            set: { value in
                var strip = self.mixerStrips[stem]
                strip[keyPath: control] = value
                self.changeStrip(stem, to: strip)
            })
    }
}

extension Stem {
    /// What No guitar leaves, said in one sentence wherever the guitar is
    /// turned off: Guitar & Other holds piano, synths and strings too, and
    /// saying so keeps a missing piano from reading as a fault. In plain
    /// words, and short, as it follows "the guitar is off" beside a button:
    /// not "keys", which reads as the Key control, nor "pads".
    static let noGuitarSaid =
        "Only the drums, bass and vocals play: any piano, synths or strings are off too."

    /// The name a guitarist recognizes; the guitar lives in "other".
    var displayName: String {
        switch self {
        case .drums: "Drums"
        case .bass: "Bass"
        case .other: "Guitar & Other"
        case .vocals: "Vocals"
        }
    }

    /// What its track holds, said where turning it off would surprise:
    /// Guitar & Other takes any piano, synths or strings with the guitar.
    var holds: String {
        switch self {
        case .drums: "the drums"
        case .bass: "the bass"
        case .other: "every guitar part, and any piano, synths or strings with it"
        case .vocals: "the singing"
        }
    }
}

extension FocusBand {
    /// How the band reads in the mixer and the Playback menu.
    var title: String {
        switch self {
        // Not "Bass": the band holds the kick and every part's low notes,
        // and the mixer's Bass is the bass part alone.
        case .lows: "Lows"
        case .lowMids: "Low Mids"
        case .highMids: "High Mids"
        case .highs: "Highs"
        }
    }

    /// What the band holds, in the words a guitarist uses. A guitar's
    /// notes sit low: open high E is 330 Hz, its 22nd fret under 1.2 kHz,
    /// so a solo is in Low Mids, and High Mids hold its bite and attack.
    var heard: String {
        switch self {
        case .lows: "bass, kick drum and low strings"
        case .lowMids: "most guitar notes, piano and voice"
        case .highMids: "pick attack and the bite of guitar and voice"
        case .highs: "cymbals, hi-hat and breath"
        }
    }

    /// Its frequencies, for a help tag: "250 Hz to 1 kHz".
    var hertz: String {
        let named = { (hertz: Double) in
            hertz >= 1_000 ? "\(Int(hertz / 1_000)) kHz" : "\(Int(hertz)) Hz"
        }
        return "\(named(range.lowerBound)) to \(named(range.upperBound))"
    }
}

#Preview("Whole song") {
    MixerInspector(model: .preview())
        .frame(width: 300, height: 760)
}

// The window at its least height: the inspector's room under the
// toolbar, every fader in it.
#Preview("At the window's least height") {
    MixerInspector(model: .preview())
        .frame(width: 300, height: 470)
}

#Preview("Hearing only the lows") {
    let model = PlayerModel.preview()
    model.focus = .lows
    // Scrolled to the end, near which Pick Out a Range is, at the inspector's size.
    return MixerInspector(model: model)
        .defaultScrollAnchor(.bottom)
        .frame(width: 300, height: 760)
}

#Preview("The tuning, measured") {
    // Scrolled to the end, where the tuning is, at the inspector's size.
    let song = PreviewLibrary.typicalSong.setting(\.recordingTuningSemitones, to: 0.23)
    MixerInspector(model: .preview(song))
        .defaultScrollAnchor(.bottom)
        .frame(width: 300, height: 760)
}

import AudioEngine
import Journal
import SwiftUI
import Theory
import Tuner

/// The tuner (docs/design.md, *Guided step views*): the note, a needle from
/// flat to sharp with an in-tune band, what to do, Auto and the six
/// strings to choose from, the tuning, and, for an interface with more
/// than one input, the guitar's input it hears. `ownTuner`, when given,
/// offers "I'll use my own tuner". The pitch of A is set in Settings ›
/// Advanced; it shows beside the tuning only when it isn't 440 Hz, so a
/// pitch changed there is never forgotten. With someone else practicing
/// here, it says whose input and pitch of A it uses.
struct TunerView: View {
    @Bindable var model: TunerModel
    var ownTuner: (() -> Void)?
    /// Who's practicing, whose input and pitch of A these are; none in a
    /// preview of one person's, or while no journal is open.
    @Environment(PeopleModel.self) private var people: PeopleModel?
    /// The sound input, which says whether there are inputs to choose.
    @Environment(MacInput.self) private var macInput: MacInput?
    /// The person's preferences, the input chosen among them.
    @Environment(PreferencesModel.self) private var preferences: PreferencesModel?

    var body: some View {
        VStack(spacing: 20) {
            if let problem = model.problem {
                unheard(problem)
            } else {
                note
            }
            Needle(reading: model.reading)
                .frame(height: 60)
                .frame(maxWidth: 480)
            advice
                .font(.title3)
            strings
            // What it tunes to, under the strings it sets: the tuning, and
            // beside it the pitch of A when it isn't 440 Hz.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { tunesTo }
                VStack(spacing: 8) { tunesTo }
            }
            // What it hears, on a row of its own: between the tuning and
            // its pitch of A, the pitch read as a note on the input.
            GuitarInputPicker()
            // On the page, not as a subtitle (App/CLAUDE.md, *HIG*): the
            // tuner open as someone else is chosen tunes with theirs.
            if let whose = people?.whoseSettings {
                Text("Using \(whose)'s guitar input and pitch of A.")
                    .multilineTextAlignment(.center)
            }
            if let ownTuner {
                Button("I'll Use My Own Tuner", action: ownTuner)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { model.open() }
        .onDisappear { model.close() }
    }

    /// The note to tune to and, under it, the string: tuning a string, its
    /// own note, the octave going without saying ("5th string, A"); near
    /// no string, the note heard with its octave, as on a chromatic tuner.
    private var note: some View {
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(model.reading.map { $0.string?.note ?? $0.note } ?? "–")
                    .font(.system(size: 96, weight: .semibold))
                if let reading = model.reading, reading.string == nil {
                    Text("\(reading.octave)").font(.title)
                }
            }
            Text(model.reading?.string.map(Self.named) ?? " ")
                .font(.title3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.reading.map(Self.spokenNote) ?? "No note")
        .accessibilityAddTraits(.isStaticText)
    }

    /// The tuning, and the pitch of A, where it isn't 440 Hz.
    @ViewBuilder private var tunesTo: some View {
        TuningChooser(tuning: $model.tuning)
        if !model.pitchOfA.isStandard {
            Text("Tuning to A = \(model.pitchOfA.shownHertz) Hz, as set in Settings › Advanced")
        }
    }

    /// What to do: in tune behind a green mark, as green words are too
    /// faint to read.
    @ViewBuilder private var advice: some View {
        if let reading = model.reading, reading.isInTune {
            TintedIconLabel.success(reading.advice)
        } else {
            Text(model.reading?.advice ?? waiting)
        }
    }

    /// The advice with no reading: what the tuner waits for, listening.
    /// Whose note rings is said, as the person plucks their own beside it.
    private var waiting: String {
        guard model.isListening else { return " " }
        switch model.waitsOutItsReference {
        case .string(let string): return "Listening again when the tuner's \(string.note) ends"
        case .note: return "Listening again when the tuner's note ends"
        case nil:
            return listeningOn.map { "Play one string. Listening on \($0)." } ?? "Play one string"
        }
    }

    /// The input it listens on, where there are inputs to choose: hearing
    /// nothing, the guitar may be plugged into the other.
    private var listeningOn: String? {
        guard macInput?.reading.offersAChoice == true, let preferences else { return nil }
        switch preferences.guitarInput {
        case .single(let index): return "Input \(index + 1)"
        case .stereoPair: return "Inputs 1 and 2"
        }
    }

    /// "5th string, A".
    private static func named(_ string: GuitarString) -> String {
        "\(string.ordinal) string, \(string.note)"
    }

    /// The note as VoiceOver reads it: the string being tuned, or the note
    /// heard with its octave.
    private static func spokenNote(_ reading: TunerReading) -> String {
        reading.string.map(named) ?? "\(reading.note) \(reading.octave)"
    }

    /// In the note's place, where the eye goes first: why the tuner can't
    /// hear, and the way to let it.
    private func unheard(_ problem: InputProblem) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "mic.slash")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            InputProblemView(problem: problem, alignment: .center)
                .frame(maxWidth: 420)
        }
    }

    /// Auto, then the strings, as one row to choose from: a string clicked
    /// plays its note and is the one measured from, however far off; Auto
    /// finds the string played, so strings plucked in turn need no clicks.
    private var strings: some View {
        HStack(alignment: .top, spacing: 8) {
            ChoiceButton(
                isChosen: model.target.choice == .auto, label: "Auto",
                hint: "Finds the string you play", action: model.chooseAuto
            ) {
                Text("Auto")
            }
            ForEach(model.tuning.strings, id: \.number) { string in
                ChoiceButton(
                    isChosen: model.target.choice == .string(string),
                    label: "\(string.ordinal) string, \(Self.spoken(string))",
                    hint: "Plays its note, and tunes this string only"
                ) {
                    model.pick(string)
                } content: {
                    // Numbered, as Drop D's two D strings look alike
                    // otherwise. The string Auto finds is named under the
                    // needle, not shaded here, a third look in one row.
                    Label("\(string.number) \(string.name)", systemImage: "speaker.wave.2.fill")
                }
            }
        }
        .font(.title3.bold())
    }

    /// A string's note as VoiceOver reads it, after its number, which
    /// tells apart two strings of one note (Drop D's 6th and 4th): the
    /// top string's is the high one ("high E♭" in E♭ standard).
    private static func spoken(_ string: GuitarString) -> String {
        string.number == 1 ? "high \(string.note)" : string.note
    }
}

/// One of a row's choices: a button, the chosen one filled and underlined,
/// so its shape as well as its color says so, and announced as selected.
private struct ChoiceButton<Content: View>: View {
    let isChosen: Bool
    let label: String
    let hint: String
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 4) {
            button
                .accessibilityLabel(label)
                .accessibilityHint(hint)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            Capsule()
                .fill(.primary)
                .frame(width: 24, height: 3)
                .opacity(isChosen ? 1 : 0)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var button: some View {
        if isChosen {
            Button(action: action) { content }.buttonStyle(.borderedProminent)
        } else {
            Button(action: action) { content }.buttonStyle(.bordered)
        }
    }
}

/// The tuning, on a button that lists every tuning to choose from, as a
/// menu does. The list is a popover of radio buttons, not a menu: SwiftUI's
/// menu button fails the accessibility audit's action check.
private struct TuningChooser: View {
    @Binding var tuning: GuitarTuning
    @State private var isChoosing = false

    var body: some View {
        Button {
            isChoosing = true
        } label: {
            HStack(spacing: 6) {
                Text("Tuning: \(tuning.name)")
                Image(systemName: "chevron.down").font(.caption).accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Tuning: \(tuning.name)")
        .accessibilityHint("Lists the tunings to choose from")
        .popover(named: "Tunings", isPresented: $isChoosing, arrowEdge: .bottom) {
            // Choosing one closes the list, as choosing from a menu does.
            Picker("Tuning", selection: Binding(get: { tuning }, set: choose)) {
                ForEach(GuitarTuning.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(16)
        }
    }

    private func choose(_ chosen: GuitarTuning) {
        tuning = chosen
        isChoosing = false
    }
}

/// A scale from 50 cents flat to 50 sharp, ♭ and ♯ at its ends, with a
/// needle at the reading. The in-tune band and the full-height middle mark
/// show only once a note is heard: before that, nothing on it looks in
/// tune.
private struct Needle: View {
    let reading: TunerReading?

    private var cents: Double? { reading?.cents }
    private var isInTune: Bool { reading?.isInTune == true }

    var body: some View {
        // ♭ and ♯ sit on the line the ticks stand on.
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            end("♭")
            scale
                .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
            end("♯")
        }
    }

    /// An end of the scale, for the eye: VoiceOver reads the needle as
    /// sharp or flat.
    private func end(_ symbol: String) -> some View {
        Text(symbol)
            .font(.title.weight(.semibold))
            .accessibilityHidden(true)
    }

    private var scale: some View {
        Canvas { context, size in
            let middle = size.width / 2
            let perCent = size.width / 100
            if cents != nil {
                let band = CGRect(
                    x: middle - InTune.cents * perCent, y: 0,
                    width: 2 * InTune.cents * perCent, height: size.height)
                context.fill(
                    Path(roundedRect: band, cornerRadius: 4), with: .color(.green.opacity(0.3)))
            }
            for tick in stride(from: -50, through: 50, by: 10) {
                let isTarget = tick == 0 && cents != nil
                let x = middle + Double(tick) * perCent
                let length = isTarget ? size.height : size.height * 0.4
                var line = Path()
                line.move(to: CGPoint(x: x, y: size.height - length))
                line.addLine(to: CGPoint(x: x, y: size.height))
                context.stroke(line, with: .color(.secondary), lineWidth: isTarget ? 2 : 1)
            }
            if let cents {
                drawNeedle(at: middle + max(-50, min(50, cents)) * perCent, in: context, size)
            }
        }
        .accessibilityRepresentation {
            // A level indicator: SwiftUI's Gauge reaches accessibility with
            // no standard role.
            ProgressView(value: (max(-50, min(50, cents ?? 0)) + 50) / 100) {
                Text("Tuning needle")
            }
            .accessibilityValue(words)
        }
    }

    /// The needle: a line in the primary color, which stands out on
    /// either appearance, under a cap colored green in tune and orange
    /// off it.
    private func drawNeedle(at x: Double, in context: GraphicsContext, _ size: CGSize) {
        let capRadius = 6.0
        var needle = Path()
        needle.move(to: CGPoint(x: x, y: capRadius))
        needle.addLine(to: CGPoint(x: x, y: size.height))
        context.stroke(needle, with: .color(.primary), lineWidth: 3)
        let cap = Path(
            ellipseIn: CGRect(
                x: x - capRadius, y: 0, width: 2 * capRadius, height: 2 * capRadius))
        context.fill(cap, with: .color(isInTune ? .success : .orange))
        context.stroke(cap, with: .color(.primary), lineWidth: 1.5)
    }

    /// The needle as VoiceOver reads it, in the advice's words: how far
    /// shows in the drawing, never as cents.
    private var words: String {
        guard let cents else { return "no note" }
        if isInTune { return "in tune" }
        return cents > 0 ? "sharp" : "flat"
    }
}

#Preview("A string, 8 cents sharp") {
    TunerView(model: .preview(.aString(cents: 8)))
        .frame(width: 560, height: 480)
}

#Preview("A string in tune") {
    TunerView(model: .preview(.aString(cents: 1)))
        .frame(width: 560, height: 480)
}

#Preview("Waiting for a string") {
    TunerView(model: .preview(.silence))
        .frame(width: 560, height: 480)
}

#Preview("Waiting out the tuner's A, heard through the microphone") {
    TunerView(model: .preview(.silence, chosenString: 5, waitingOutItsReference: true))
        .frame(width: 560, height: 480)
}

#Preview("Drop D, low string flat, with own tuner") {
    TunerView(
        model: .preview(.string(hertz: 73.42 * pow(2, -30.0 / 1_200)), tuning: .dropD),
        ownTuner: {}
    )
    .frame(width: 560, height: 480)
}

#Preview("E♭ standard, low string flat, read in flats") {
    TunerView(
        model: .preview(
            .string(hertz: 77.78 * pow(2, -20.0 / 1_200)), tuning: .halfStepDown)
    )
    .frame(width: 560, height: 480)
}

#Preview("Tuning to A = 442 Hz, set in Settings") {
    TunerView(model: .preview(.string(hertz: 110.5), pitch: PitchOfA(hertz: 442)))
        .frame(width: 560, height: 480)
}

#Preview("A two-input interface, its input to choose, at 442 Hz") {
    TunerView(model: .preview(.aString(cents: 8), pitch: PitchOfA(hertz: 442)))
        .frame(width: 560, height: 480)
        .environment(MacInput.aTwoInputInterface)
        .environment(PreferencesModel.preview(.empty()))
}

#Preview("Waiting on a two-input interface, Sam's, Ana practicing here too") {
    let library = PreviewLibrary.practiced()
    return TunerView(model: .preview(.silence))
        .frame(width: 560, height: 520)
        .environment(MacInput.aTwoInputInterface)
        .environment(PreferencesModel.preview(library) { $0.guitarInput = .single(1) })
        .environment(PeopleModel.preview(library, adding: ["Ana"]))
}

#Preview("A long name, practicing beside Sam") {
    let name = "Maria Fernanda Castellanos-Whitfield"
    return TunerView(model: .preview(.aString(cents: 8)))
        .frame(width: 560, height: 520)
        .environment(PeopleModel.preview(.practiced(), adding: [name], practicing: name))
}

#Preview("C♯ standard, the low string chosen, still at E") {
    TunerView(
        model: .preview(.string(hertz: 82.41), tuning: .cSharpStandard, chosenString: 6)
    )
    .frame(width: 560, height: 480)
}

#Preview("A fretted A4, near no string") {
    TunerView(model: .preview(.string(hertz: 440)))
        .frame(width: 560, height: 480)
}

#Preview("C♯ standard at A = 442 Hz, the tuning and pitch side by side") {
    TunerView(model: .preview(.silence, tuning: .cSharpStandard, pitch: PitchOfA(hertz: 442)))
        .frame(width: 560, height: 480)
}

#Preview("Microphone not allowed") {
    TunerView(model: .preview(.silence, allowed: false))
        .frame(width: 560, height: 480)
}

#Preview("No input connected") {
    TunerView(model: .preview(.unplugged))
        .frame(width: 560, height: 480)
}

#Preview("Starting again as the input changed, its reading gone") {
    TunerView(
        model: TunerModel(
            source: SynthesizedInput(.silence), pitchOfA: { .standard }, silentReference: true,
            mayListen: { true }, listening: .starting(screens: 1, lastFailure: nil))
    )
    .frame(width: 560, height: 480)
}

#Preview("Starting again as an input is chosen, none before") {
    TunerView(
        model: TunerModel(
            source: SynthesizedInput(.silence), pitchOfA: { .standard }, silentReference: true,
            mayListen: { true }, listening: .starting(screens: 1, lastFailure: .noInput))
    )
    .frame(width: 560, height: 480)
}

#Preview("A string sharp, dark") {
    TunerView(model: .preview(.aString(cents: 8)))
        .frame(width: 560, height: 480)
        .preferredColorScheme(.dark)
}

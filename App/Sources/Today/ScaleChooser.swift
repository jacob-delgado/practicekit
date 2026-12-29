import AudioEngine
import Practice
import SwiftUI
import Theory

/// Choosing a scale (docs/design.md, *Choose Scale*): its home note, a
/// scale or a mode, and where on the neck, with its notes and what it is
/// before choosing; or the next one on the path.
struct ScaleChooser: View {
    /// The path's next scale, as its button says it.
    let pathTitle: String
    /// The scale of today's song's confirmed key, offered beside the path.
    let songScale: SongScale?
    /// What the modes build on that is still to do, said when a mode is
    /// chosen; nil once all are done.
    let modesStillToDo: String?
    /// The scale drill chosen, or nil when cancelled.
    let done: (Drill?) -> Void
    @State private var key: PitchClass
    @State private var type: ScaleType
    @State private var position: ScalePosition
    /// The type last chosen of each family, which switching back returns to.
    @State private var lastOfFamily: [Family: ScaleType] = [:]
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    init(
        initial: ScaleStep?, pathTitle: String, songScale: SongScale? = nil,
        modesStillToDo: String? = nil, done: @escaping (Drill?) -> Void
    ) {
        self.pathTitle = pathTitle
        self.songScale = songScale
        self.modesStillToDo = modesStillToDo
        self.done = done
        let scale = initial?.scale ?? Scale(key: PitchClass(9), type: .minorPentatonic)
        _key = State(initialValue: scale.key)
        _type = State(initialValue: scale.type)
        _position = State(
            initialValue: Self.shape(
                initial?.position ?? .number(1), among: Fretboard.shapes(of: scale))
        )
    }

    /// Which list the type is chosen from: one at a time, so the choice is
    /// one group that arrow keys and VoiceOver move through.
    private enum Family: String, CaseIterable {
        case scales = "Scales"
        case modes = "Modes"

        var types: [ScaleType] {
            switch self {
            case .scales: [.major, .naturalMinor, .majorPentatonic, .minorPentatonic, .blues]
            case .modes: [.mixolydian, .dorian, .lydian, .phrygian]
            }
        }

        init(of type: ScaleType) {
            self = Self.modes.types.contains(type) ? .modes : .scales
        }
    }

    /// The family showing; choosing the other returns to its type last
    /// chosen, else its first.
    private var family: Binding<Family> {
        Binding(
            get: { Family(of: type) },
            set: { chosen in
                guard chosen != Family(of: type) else { return }
                lastOfFamily[Family(of: type)] = type
                type = lastOfFamily[chosen] ?? chosen.types[0]
            })
    }

    private var scale: Scale { Scale(key: key, type: type) }
    private var shapes: [ScalePosition] { Fretboard.shapes(of: scale) }
    private var step: ScaleStep { ScaleStep(scale, Self.shape(position, among: shapes)) }

    /// `position` if it is among `shapes`; else, for the open position,
    /// the box that plays its notes, the lowest; else the first box.
    private static func shape(
        _ position: ScalePosition, among shapes: [ScalePosition]
    )
        -> ScalePosition
    {
        guard !shapes.contains(position) else { return position }
        return position == .open ? shapes.first ?? .number(1) : .number(1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Choose Scale").sheetTitleStyle()
            // The one-click choices first, then any scale.
            quickPicks
            Divider()
            // Every choice in sight, with no scrolling in the smallest window:
            // segments and radio buttons, not pop-up menus, whose missing
            // show-menu action fails the accessibility audit. Labels end on
            // one edge and controls start on one, as a Mac form sets them.
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 8, verticalSpacing: 12) {
                GridRow {
                    Text("Home note:").gridColumnAlignment(.trailing)
                    HomeNotePicker(selection: $key)
                }
                GridRow {
                    Text("Type:")
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("Scales or modes", selection: family) {
                            ForEach(Family.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("Family")
                        types(Family(of: type))
                    }
                }
                GridRow {
                    Text(shapeWord)
                    Picker("Frets", selection: $position) {
                        ForEach(shapes, id: \.self) { shape in
                            // "1 (5–8)" in the segment; said and shown on
                            // hover in full. Help sets the hint as well as
                            // the tooltip: cleared, the name is said once.
                            let name = Self.fretsName(scale, shape)
                            Text(Self.fretsLabel(scale, shape)).tag(shape)
                                .accessibilityLabel(name)
                                .help(name)
                                .accessibilityHint(Text(""))
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("Position")
                }
            }
            preview
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") { done(.scale(.chosen(step))) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        // As tall as the smallest window, and taller only when a mode's
        // advice and the song's scale both show: squeezed, the scales'
        // descriptions would drop.
        .frame(width: 680)
        .frame(minHeight: 560)
        // A scale's open position may play a numbered shape's notes, and
        // isn't offered then: chosen, it goes to that shape.
        .onChange(of: scale) {
            position = Self.shape(position, among: shapes)
        }
        // What plays follows the choice, so it is always what is heard.
        .onChange(of: scale) {
            if listener.sound == .comparison { hear(.comparison) }
        }
        .modifier(SharesTheClick(listener: listener, metronome: metronome))
    }

    /// The chosen scale up and down over a steady home note, a mode after
    /// its home's major or minor: heard before it is chosen.
    private var hearButton: some View {
        let hearing = listener.sound == .comparison
        let heard = Hearable(scale).heard
        // Named as the scale step's and Theory's are: what it plays, a
        // mode after its home's major or minor.
        let title = "Hear " + heard.map(\.name.titleCased).joined(separator: ", Then ")
        return Button(
            hearing ? "Stop the Scale" : title,
            systemImage: hearing ? "stop.fill" : "play.fill"
        ) {
            hear(hearing ? .silent : .comparison)
        }
        .accessibilityLabel(Spelling.spoken(hearing ? "Stop the Scale" : title))
        .help(
            "\(heard.map(\.name).joined(separator: ", then ").capitalizedFirst), up and down over a steady \(scale.notes.first ?? "")"
        )
    }

    private func hear(_ sound: StepSound) {
        listener.play(sound, of: Hearable(scale), click: metronome)
    }

    /// The scales chosen in one click, together: the song's and the path's
    /// next, each on a row of its own, as one row cuts both names short.
    private var quickPicks: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let songScale {
                Button(songScale.offer) { done(.scale(.chosen(songScale.step))) }
                    .help("Practice the scale of \(songScale.songName)'s key")
                    .accessibilityLabel(Spelling.spoken(songScale.offer))
                // While the song's mode waits for its groundwork, what fits.
                if modesStillToDo != nil, let pentatonic = songScale.pentatonic {
                    Button(pentatonic.offer) { done(.scale(.chosen(pentatonic.step))) }
                        .help("Practice the pentatonic that fits \(songScale.songName)")
                        .accessibilityLabel(Spelling.spoken(pentatonic.offer))
                }
            }
            Button(pathTitle) { done(.scale(.nextOnPath)) }
                .accessibilityLabel(Spelling.spoken(pathTitle))
                .help(
                    "Your scale path reaches each mode after the major or minor scale on its home, in the same shape."
                )
        }
    }

    /// One radio button a type in `family`, each with what it is.
    private func types(_ family: Family) -> some View {
        // Named beside the Type: label, whose word it carries.
        Picker("Type, \(family.rawValue.lowercased())", selection: $type) {
            ForEach(family.types, id: \.self) { item in
                // One text, so the buttons stay one group that arrow keys move through.
                Text("\(Self.title(item))\n\(Text(description(of: item)).font(.callout))")
                    .tag(item)
            }
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        // Its whole height, or the first type's description drops.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityIdentifier(family.rawValue)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What is chosen: its notes, and what it is or how it differs.
    private var preview: some View {
        let mode = scale.type.mode.map { ModalScale(home: scale.key, mode: $0) }
        let heard = mode.flatMap { ModeGuide.heardIn($0.mode) }.map { "Heard in \($0)." }
        let advice = Family(of: type) == .modes ? modesStillToDo : nil
        let about = [mode.flatMap(ModeGuide.bridge), scale.respelling, heard]
            .compactMap(\.self).joined(separator: " ")
        // Where on the neck, as the scale step's header says it, "box 1,
        // frets 5 to 8", but with an open position's frets too.
        let place =
            step.position == .open
            ? step.placeSaid
            : step.placeOnTheNeck.prefix(1).lowercased() + step.placeOnTheNeck.dropFirst()
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(scale.name.capitalizedFirst): \(place)")
                .fontWeight(.semibold)
            HStack(alignment: .firstTextBaseline) {
                Text("Notes: \(scale.notes.joined(separator: " "))")
                Spacer()
                hearButton
            }
            if !about.isEmpty { Text(about) }
            if let advice { Text(advice).padding(.top, 4) }
        }
    }

    private static func title(_ type: ScaleType) -> String {
        switch type {
        case .major: "Major (Ionian)"
        case .naturalMinor: "Natural minor (Aeolian)"
        default: type.name.capitalizedFirst
        }
    }

    /// What a type is, the modes named with their notes on this home.
    private func description(of type: ScaleType) -> String {
        switch type {
        case .majorPentatonic: "Five notes of major, no two a fret apart."
        case .minorPentatonic: "Five notes of minor: the rock and blues box."
        case .blues: bluesNote
        case .major: brief(of: .ionian)
        case .naturalMinor: brief(of: .aeolian)
        case .lydian: brief(of: .lydian)
        case .mixolydian: brief(of: .mixolydian)
        case .dorian: brief(of: .dorian)
        case .phrygian: brief(of: .phrygian)
        }
    }

    /// The blue note named, on the chosen home: "Minor pentatonic plus
    /// the blue note, E♭, between D and E."
    private var bluesNote: String {
        let notes = Scale(key: key, type: .blues).notes
        guard notes.count == 6 else { return "Minor pentatonic with the blue note added." }
        return
            "Minor pentatonic plus the blue note, \(notes[3]), between \(notes[2]) and \(notes[4])."
    }

    /// The mode in one line on the chosen home note.
    private func brief(of mode: Mode) -> String {
        ModeGuide.brief(of: ModalScale(home: key, mode: mode))
    }

    /// What the shapes are called, as the scale step's header calls them:
    /// "Box:" for the minor pentatonic and the blues, else "Position:".
    private var shapeWord: String {
        let name = ScaleStep(scale, .number(1)).placeName
        return (name.split(separator: " ").first.map(String.init) ?? name).capitalizedFirst + ":"
    }

    /// "1 (5–8)": the shape's number, then its frets, in their order up the
    /// neck; "Open".
    private static func fretsLabel(_ scale: Scale, _ shape: ScalePosition) -> String {
        guard case .number(let number) = shape else { return "Open" }
        let range = Fretboard.frets(of: scale, in: shape)
        return "\(number) (\(range.lowerBound)–\(range.upperBound))"
    }

    /// "Frets 5 to 8, box 1", "Open position, frets 0 to 3": the frets
    /// first, as the segments are in their order up the neck.
    private static func fretsName(_ scale: Scale, _ shape: ScalePosition) -> String {
        let step = ScaleStep(scale, shape)
        return shape == .open
            ? step.placeSaid.capitalizedFirst
            : "\(step.fretsSaid.capitalizedFirst), \(step.placeName)"
    }
}

#Preview("The song's scale offered") {
    ScaleChooser(
        initial: nil, pathTitle: "Next on Your Path (A minor pentatonic, box 1)",
        songScale: SongScale(
            songName: "Harbor Road", confirmed: ModalScale(home: PitchClass(7), mode: .mixolydian),
            shift: .none, passed: [])
    ) { _ in }
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
    .environment(MetronomeModel(offline: true))
}

#Preview("A mode chosen, with all still to do first") {
    ScaleChooser(
        initial: ScaleStep(Scale(key: PitchClass(1), type: .phrygian), .number(1)),
        pathTitle: "Next on Your Path (A minor pentatonic, box 1)",
        songScale: SongScale(
            songName: "Harbor Road", confirmed: ModalScale(home: PitchClass(7), mode: .mixolydian),
            shift: .none, passed: []),
        modesStillToDo: TheoryLesson.modesStillToDo(done: [], passedScales: [])
    ) { _ in }
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
    .environment(MetronomeModel(offline: true))
    // As a sheet takes it: its ideal height.
    .fixedSize()
}

#Preview("A mode chosen") {
    ScaleChooser(
        initial: ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .open),
        pathTitle: "Next on Your Path (A minor pentatonic, box 1)"
    ) { _ in }
    .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
    .environment(MetronomeModel(offline: true))
}

import Practice
import SwiftUI
import Theory

/// Choosing a scale (docs/design.md, *Choose Scale*): its home note, a
/// scale or a mode, and where on the neck, with its notes and what it is
/// before choosing; or the next one on the path.
struct ScaleChooser: View {
    /// The path's next scale, as its button says it.
    let pathTitle: String
    /// The scale drill chosen, or nil when cancelled.
    let done: (Drill?) -> Void
    @State private var key: Int
    @State private var type: ScaleType
    @State private var position: ScalePosition

    init(initial: ScaleStep?, pathTitle: String, done: @escaping (Drill?) -> Void) {
        self.pathTitle = pathTitle
        self.done = done
        _key = State(initialValue: initial?.scale.key.value ?? 9)
        _type = State(initialValue: initial?.scale.type ?? .minorPentatonic)
        _position = State(initialValue: initial?.position ?? .number(1))
    }

    private static let scales: [ScaleType] = [
        .major, .naturalMinor, .majorPentatonic, .minorPentatonic, .blues,
    ]
    private static let modes: [ScaleType] = [.mixolydian, .dorian, .lydian, .phrygian]

    private var scale: Scale { Scale(key: PitchClass(key), type: type) }
    private var step: ScaleStep { ScaleStep(scale, shapes.contains(position) ? position : .open) }

    /// The scale's shapes up the neck, lowest first.
    private var shapes: [ScalePosition] {
        let count = scale.type.intervals.count == 7 ? 7 : 5
        return ([.open] + (1...count).map(ScalePosition.number))
            .sorted { Self.frets(scale, $0).lowerBound < Self.frets(scale, $1).lowerBound }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose Scale").font(.headline)
            // Every choice in sight, with no scrolling in the smallest window:
            // segments and radio buttons, not pop-up menus, which assistive
            // apps can't press.
            HStack(alignment: .top) {
                Text("Home note")
                Spacer()
                // Two rows of six, so a black key fits both its names.
                VStack(alignment: .trailing) {
                    homeNotes(0..<6)
                    homeNotes(6..<12)
                }
            }
            HStack(alignment: .top, spacing: 24) {
                types(Self.scales, named: "Scales")
                types(Self.modes, named: "Modes")
            }
            Picker("Frets", selection: $position) {
                ForEach(shapes, id: \.self) { shape in
                    Text(Self.fretsLabel(scale, shape)).tag(shape)
                }
            }
            .pickerStyle(.segmented)
            .fixedSize()
            .accessibilityIdentifier("Position")
            preview
            Spacer(minLength: 0)
            HStack {
                Button(pathTitle) { done(.scale(.nextOnPath)) }
                    .help(
                        "Your path brings each mode after the major or minor scale on its home, in the same shape."
                    )
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Choose") { done(.scale(.chosen(step))) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 600, height: 560)
        // A five-note scale has five shapes: one chosen past them goes back
        // to the first.
        .onChange(of: type) {
            if !shapes.contains(position) { position = .number(1) }
        }
    }

    /// The home notes in `pitches`, as segments of one row.
    private func homeNotes(_ pitches: Range<Int>) -> some View {
        Picker(
            "Home note",
            selection: Binding<Int?>(
                get: { pitches.contains(key) ? key : nil },
                set: { if let chosen = $0 { key = chosen } })
        ) {
            ForEach(Array(pitches), id: \.self) { Text(Self.homeName($0)).tag(Optional($0)) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 400)
        .accessibilityIdentifier("Key")
    }

    /// One radio button a type in `list`, each with what it is, under `name`.
    private func types(_ list: [ScaleType], named name: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(name).fontWeight(.semibold)
            Picker(
                name,
                selection: Binding<ScaleType?>(
                    get: { list.contains(type) ? type : nil },
                    set: { if let chosen = $0 { type = chosen } })
            ) {
                ForEach(list, id: \.self) { item in
                    // One text, so the buttons stay one group that arrow keys move through.
                    (Text(Self.title(item)) + Text("\n")
                        + Text(description(of: item)).font(.callout))
                        .tag(Optional(item))
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .accessibilityIdentifier(name)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What is chosen: its notes, and what it is or how it differs.
    private var preview: some View {
        let frets = Self.frets(scale, step.position)
        let mode = scale.type.mode.map { ModalScale(home: scale.key, mode: $0) }
        let heard = mode.flatMap { ModeGuide.heardIn($0.mode) }.map { "Heard in \($0)." }
        let about = [mode.flatMap(ModeGuide.bridge), mode.flatMap(ModeGuide.respelling), heard]
            .compactMap(\.self).joined(separator: " ")
        return VStack(alignment: .leading, spacing: 4) {
            Text("\(step.title.capitalizedFirst): frets \(frets.lowerBound) to \(frets.upperBound)")
                .fontWeight(.semibold)
            Text("Notes: \(scale.notes.joined(separator: " "))")
            if !about.isEmpty { Text(about) }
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
        if let mode = type.mode {
            let scale = ModalScale(home: PitchClass(key), mode: mode)
            let changes = scale.changes.map { "\($0.note), not \($0.instead)" }
            return "\(scale.notes[0]) \(mode.isMajor ? "major" : "minor") with "
                + changes.joined(separator: " and ") + "."
        }
        return switch type {
        case .major: "The everyday bright scale."
        case .naturalMinor: "The everyday dark scale."
        case .majorPentatonic: "Five notes of major, with no half steps."
        case .minorPentatonic: "Five notes of minor: the rock and blues box."
        default: "Minor pentatonic with the blue note added."
        }
    }

    /// The home note as the circle writes it, a black key's other name after.
    private static func homeName(_ pitch: Int) -> String {
        let home = PitchClass(pitch)
        let written = Key(home).tonicName
        let other = [home.name(flats: false), home.name(flats: true)].first { $0 != written }
        return other.map { "\(written)/\($0)" } ?? written
    }

    private static func frets(_ scale: Scale, _ shape: ScalePosition) -> ClosedRange<Int> {
        let frets = Fretboard.notes(of: scale, in: shape).inPosition.map(\.fret)
        return (frets.min() ?? 0)...(frets.max() ?? 0)
    }

    private static func fretsLabel(_ scale: Scale, _ shape: ScalePosition) -> String {
        let range = frets(scale, shape)
        return shape == .open ? "Open" : "\(range.lowerBound)–\(range.upperBound)"
    }
}

extension String {
    /// "f major" → "F major".
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

#Preview("A mode chosen") {
    ScaleChooser(
        initial: ScaleStep(Scale(key: PitchClass(7), type: .mixolydian), .open),
        pathTitle: "Next on My Path (A minor pentatonic, position 1)"
    ) { _ in }
}

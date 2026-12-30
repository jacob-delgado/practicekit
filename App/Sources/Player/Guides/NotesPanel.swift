import Analysis
import AudioEngine
import Library
import SwiftUI

/// The notes heard in one part, scrolling with the song (View › Show
/// Notes): for working out a riff by ear. The notes sounding now are named
/// above the roll; clicking the roll moves the play position.
struct NotesPanel: View {
    @Bindable var model: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Notes").font(.headline)
                Picker("Part", selection: $model.notesStem) {
                    ForEach(PlayerModel.pitchedStems, id: \.self) { stem in
                        Text(stem.displayName).tag(stem)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                NotesNow(model: model)
            }
            if let roll = model.noteRoll {
                NoteRollCanvas(model: model, roll: roll)
            } else if let problem = model.noteProblems[model.notesStem] {
                EmptyStateView(
                    title: "Can't Find This Part's Notes", symbol: "music.note.slash",
                    message: problem,
                    actions: [.init(title: "Try Again", perform: model.findNotes)]
                )
                // As tall as it needs, not all the player has: the panel
                // shares the window with the waveform.
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 160)
            } else {
                ProgressView("Finding notes…")
                    .frame(maxWidth: .infinity, minHeight: 160)
            }
            Text(
                "A guide from the sound, not a transcription: check it by ear. "
                    + "Shaded rows are sharps and flats."
            )
            .font(.caption)
        }
    }
}

/// The notes sounding at the play position, named: "Now: G B", as the
/// chord lane says its chord. A guitarist plays a note in any octave, so
/// the octave and where to play each are in the help; one alone says
/// where, as a riff picked note by note wants. A view of its own, as the
/// position it reads moves about thirty times a second: only this line is
/// drawn again as it does, not the panel and its part picker.
private struct NotesNow: View {
    let model: PlayerModel

    var body: some View {
        if let notes = notesNow {
            let now = said(notes)
            Text(notes.isEmpty ? now : "Now: \(now)")
                .accessibilityLabel("Notes now")
                .accessibilityValue(now)
                .help(places(of: notes))
        }
    }

    /// The notes sounding at the play position, as recorded, low to high;
    /// nil until the part's notes are found.
    private var notesNow: [Int]? {
        model.noteRoll.map { roll in roll.notes(at: model.positionSeconds).map(\.midi).sorted() }
    }

    /// Each note heard and where it's lowest on the person's guitar, as
    /// tuned and with their capo: "G2: the low E string, fret 3".
    private func places(of notes: [Int]) -> String {
        notes.map { midi in
            let name = model.heardKey.name(ofNote: midi)
            return place(of: midi).map { "\(name): \($0)" } ?? name
        }
        .joined(separator: "\n")
    }

    /// The notes by name, and one alone with where it's played lowest on
    /// the person's guitar: "G, the low E string, fret 3".
    private func said(_ notes: [Int]) -> String {
        let named = names(of: notes)
        guard notes.count == 1, let note = notes.first, let place = place(of: note) else {
            return named
        }
        return "\(named), \(place)"
    }

    /// Where a note heard is lowest on the person's guitar, as tuned and
    /// with their capo: "the low E string, fret 3".
    private func place(of midi: Int) -> String? {
        model.yourTuning.place(ofNote: midi + model.keyShift.semitones, capo: model.yourCapo)
    }

    /// The notes by name, low to high, each once: "G B"; behind a capo or
    /// on a guitar tuned down, by the shape to play and what they sound
    /// as, as the chord lane names chords: "G B (sounds A C♯)".
    private func names(of notes: [Int]) -> String {
        guard !notes.isEmpty else { return "No notes now" }
        let heard = Self.distinct(notes.map(model.heardKey.pitchName(ofNote:)))
        let shapes = Self.distinct(notes.map(model.shapesKey.pitchName(ofNote:)))
        let shown = shapes.joined(separator: " ")
        return shapes == heard ? shown : "\(shown) (sounds \(heard.joined(separator: " ")))"
    }

    /// `names` with each kept once, where it first appears.
    private static func distinct(_ names: [String]) -> [String] {
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted }
    }
}

/// The roll itself: a row per semitone, each note a bar, the play position
/// a line. The sharp and flat rows faintly banded, as a keyboard's black
/// keys, so a note's row can be counted between names. Behind the notes, a faint line on each beat the click plays and
/// a stronger one where it accents a bar, so a riff's rhythm reads against
/// the song's pulse; every row is named where its name fits, else each C,
/// the range's ends and the natural notes that fit between.
private struct NoteRollCanvas: View {
    let model: PlayerModel
    let roll: NoteRoll

    private static let height: CGFloat = 160
    private static let gutter: CGFloat = 34

    var body: some View {
        let window = model.notesWindow
        let rows = Self.rows(for: roll)
        let clicks = model.clickGrid.clicks(onBeatsAt: model.beatTimes)
            .filter { window.contains($0.seconds) }
        Canvas { context, size in
            let layout = RollLayout(size: size, window: window, rows: rows, gutter: Self.gutter)
            drawBlackKeys(in: &context, layout: layout)
            drawPulse(clicks, in: &context, layout: layout)
            drawNames(in: &context, layout: layout)
            drawNotes(in: &context, layout: layout)
            let line = Path(
                CGRect(
                    x: layout.x(model.positionSeconds) - 0.5, y: 0, width: 1, height: size.height))
            context.fill(line, with: .color(.primary))
        }
        .frame(height: Self.height)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
        .onTapGesture { point in
            // Only after the gutter: that's where time runs.
            guard let width = lastWidth, width > Self.gutter else { return }
            let fraction = (point.x - Self.gutter) / (width - Self.gutter)
            guard fraction >= 0 else { return }
            let span = window.upperBound - window.lowerBound
            model.seek(toSeconds: window.lowerBound + span * fraction)
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            lastWidth = $0
        }
        // A plain element's value never reaches VoiceOver on the Mac, so
        // the label says what's drawn, as the fretboard's does.
        .accessibilityElement()
        .accessibilityAddTraits(.isImage)
        .accessibilityIdentifier("Chart: Notes")
        .accessibilityLabel("Notes over time: \(summary(window))")
    }

    @State private var lastWidth: CGFloat?

    /// The semitones shown: the notes found, at least an octave, centered.
    private static func rows(for roll: NoteRoll) -> ClosedRange<Int> {
        guard let range = roll.range else { return 48...60 }
        let missing = max(0, 12 - (range.upperBound - range.lowerBound))
        let low = range.lowerBound - missing / 2
        return low...(low + max(range.upperBound - range.lowerBound, 12))
    }

    /// A faint band on each sharp or flat row, as heard after the key shift.
    private func drawBlackKeys(in context: inout GraphicsContext, layout: RollLayout) {
        let shift = model.keyShift.semitones
        for midi in layout.rows where !Self.naturals.contains(Self.pitchClass(midi, shift: shift)) {
            let band = CGRect(
                x: Self.gutter, y: layout.y(midi), width: layout.width, height: layout.rowHeight)
            context.fill(Path(band), with: .color(.primary.opacity(0.05)))
        }
    }

    /// A line on each beat the click plays, stronger where a bar starts.
    private func drawPulse(
        _ clicks: [ClickGrid.Click], in context: inout GraphicsContext, layout: RollLayout
    ) {
        for click in clicks {
            let startsABar = click.startsABar(of: model.bar)
            let width: CGFloat = startsABar ? 1 : 0.5
            let line = Path(
                CGRect(
                    x: layout.x(click.seconds) - width / 2, y: 0, width: width,
                    height: layout.size.height))
            context.fill(line, with: .color(.primary.opacity(startsABar ? 0.35 : 0.12)))
        }
    }

    /// Each row's note in the gutter where the names fit; where they
    /// don't, each C, with a line under it, the range's ends, and the
    /// natural notes that fit between, as a keyboard's white keys.
    private func drawNames(in context: inout GraphicsContext, layout: RollLayout) {
        let shift = model.keyShift.semitones
        for midi in layout.rows where Self.pitchClass(midi, shift: shift) == 0 {
            let line = Path(
                CGRect(
                    x: Self.gutter, y: layout.y(midi) + layout.rowHeight - 0.5,
                    width: layout.width, height: 0.5))
            context.fill(line, with: .color(.secondary.opacity(0.4)))
        }
        for (midi, center) in Self.namedRows(layout, shift: shift) {
            context.draw(
                Text(model.heardKey.name(ofNote: midi)).font(.caption2).foregroundStyle(.secondary),
                at: CGPoint(x: 2, y: center), anchor: .leading)
        }
    }

    /// The rows named and the middle of each name: every row where the
    /// names fit; else each C first, then the ends, then the natural notes
    /// between, each where it clears the names already placed. A name
    /// beside its row, or moved in at the top and bottom rather than cut,
    /// but never by more than half a row, where it would sit beside the
    /// next row and name that.
    private static func namedRows(_ layout: RollLayout, shift: Int) -> [(Int, CGFloat)] {
        func center(_ midi: Int) -> CGFloat {
            min(
                max(layout.y(midi) + layout.rowHeight / 2, nameHeight / 2),
                layout.size.height - nameHeight / 2)
        }
        let besideItsRow = { (midi: Int) in
            abs(center(midi) - layout.y(midi) - layout.rowHeight / 2) <= layout.rowHeight / 2
        }
        guard layout.rowHeight < nameHeight else { return layout.rows.map { ($0, center($0)) } }
        let isNatural = { naturals.contains(pitchClass($0, shift: shift)) }
        var placed: [Int: CGFloat] = [:]
        let clears = { (y: CGFloat) in placed.values.allSatisfy { abs($0 - y) >= nameHeight } }
        let cs = layout.rows.filter { pitchClass($0, shift: shift) == 0 }
        let ends = [layout.rows.upperBound, layout.rows.lowerBound].filter(isNatural)
        let between = layout.rows.reversed().filter(isNatural)
        for midi in cs where besideItsRow(midi) { placed[midi] = center(midi) }
        for midi in ends + between
        where placed[midi] == nil && besideItsRow(midi) && clears(center(midi)) {
            placed[midi] = center(midi)
        }
        return placed.sorted { $0.key > $1.key }.map { ($0.key, $0.value) }
    }

    /// The natural notes' places in the octave: a keyboard's white keys.
    private static let naturals: Set = [0, 2, 4, 5, 7, 9, 11]

    /// The note's place in the octave, as heard after the key shift: 0 is C.
    private static func pitchClass(_ midi: Int, shift: Int) -> Int {
        ((midi + shift) % 12 + 12) % 12
    }

    /// The height a name in the gutter needs.
    private static let nameHeight: CGFloat = 11

    /// Each note in view a bar in the tint, full while it sounds, and
    /// edged in the label color: the person picks the accent, and a faint
    /// yellow note all but vanished on the roll. A bar too thin to show a
    /// fill inside its edge, as a roll of three octaves or more draws
    /// them, is filled in the label color instead, full while it sounds
    /// and fainter the softer it is, never under 3:1 (``thinOpacity``).
    private func drawNotes(in context: inout GraphicsContext, layout: RollLayout) {
        let position = model.positionSeconds
        let window = layout.window
        for note in roll.notes where note.end > window.lowerBound && note.start < window.upperBound
        {
            guard layout.rows.contains(note.midi) else { continue }
            let start = max(layout.x(note.start), Self.gutter)
            let rect = CGRect(
                x: start, y: layout.y(note.midi) + 1,
                width: max(layout.x(note.end) - start, 2),
                height: max(layout.rowHeight - 2, 2))
            let sounding = note.start <= position && position < note.end
            let bar = Path(roundedRect: rect, cornerRadius: 2)
            if rect.height >= Self.edgedBarHeight {
                let opacity = sounding ? 1 : 0.35 + 0.5 * Double(note.strength)
                context.fill(bar, with: .style(.tint.opacity(opacity)))
                context.edgeInLabelColor(bar)
            } else {
                let opacity = sounding ? 1 : Self.thinOpacity(strength: note.strength)
                context.fill(bar, with: .color(.primary.opacity(opacity)))
            }
        }
    }

    /// The least height a bar is edged at: the edge takes a point inside
    /// each side, and under this leaves too little fill to tell a note
    /// sounding, or how strong it is.
    private static let edgedBarHeight: CGFloat = 6

    /// How strongly a thin bar not sounding is drawn in the label color:
    /// at its floor, 0.55, the softest note measures 3.4:1 on the roll in
    /// the light and 4.2:1 in the dark, a sharp's band under it or not
    /// (the three-octave preview's renders), over the 3:1 a mark needs.
    private static func thinOpacity(strength: Float) -> Double {
        0.55 + 0.3 * Double(strength)
    }

    /// The notes in view, for VoiceOver.
    private func summary(_ window: ClosedRange<Double>) -> String {
        let names = roll.notes.filter { $0.end > window.lowerBound && $0.start < window.upperBound }
            .prefix(12).map { model.heardKey.name(ofNote: $0.midi) }
        return names.isEmpty ? "No notes in view" : names.joined(separator: ", ")
    }
}

/// Where the roll draws a time and a note.
private struct RollLayout {
    let size: CGSize
    let window: ClosedRange<Double>
    let rows: ClosedRange<Int>
    let gutter: CGFloat

    var width: CGFloat { size.width - gutter }
    var rowHeight: CGFloat { size.height / CGFloat(rows.count) }

    func x(_ seconds: Double) -> CGFloat {
        let span = max(window.upperBound - window.lowerBound, 0.001)
        return gutter + CGFloat((seconds - window.lowerBound) / span) * width
    }

    func y(_ midi: Int) -> CGFloat {
        CGFloat(rows.upperBound - midi) * rowHeight
    }
}

#Preview("The guitar's notes") {
    let model = PlayerModel.preview()
    model.noteRolls[.other] = PlayerModel.previewNoteRoll
    model.beatTimes = PlayerModel.previewBeats
    return NotesPanel(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("The guitar's notes, a yellow accent") {
    let model = PlayerModel.preview()
    model.noteRolls[.other] = PlayerModel.previewNoteRoll
    model.beatTimes = PlayerModel.previewBeats
    return NotesPanel(model: model)
        .frame(width: 720)
        .padding()
        .tint(.yellow)
}

#Preview("Three octaves of notes, thin bars") {
    let model = PlayerModel.preview()
    let step = 30 / 92.0
    let rising = Array(40...76)
    model.noteRolls[.other] = NoteRoll(
        notes: rising.enumerated().map { index, midi in
            let start = Double(index % 16) * step
            return NoteRoll.Note(
                midi: midi, start: start, end: start + step * 0.9,
                strength: index.isMultiple(of: 3) ? 1 : 0)
        })
    model.beatTimes = PlayerModel.previewBeats
    return NotesPanel(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Finding notes") {
    NotesPanel(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("A part that couldn't be read") {
    let model = PlayerModel.preview()
    model.noteProblems[.other] =
        "This part's sound couldn't be read. The song still plays: work its notes out by ear, "
        + "or try again."
    return NotesPanel(model: model)
        .frame(width: 720)
        .padding()
}

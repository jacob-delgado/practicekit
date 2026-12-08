import Analysis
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
                Text(now)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Notes now")
                    .accessibilityValue(now)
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
            Text("A guide from the sound, not a transcription: check it by ear.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    /// The notes sounding at the play position, lowest first.
    private var now: String {
        guard let roll = model.noteRoll else { return "" }
        let names = roll.notes(at: model.positionSeconds).map(\.midi).sorted()
            .map(model.heardKey.name(ofNote:))
        return names.isEmpty ? "No notes now" : names.joined(separator: " ")
    }
}

/// The roll itself: a row per semitone, each note a bar, the play position
/// a line.
private struct NoteRollCanvas: View {
    let model: PlayerModel
    let roll: NoteRoll

    private static let height: CGFloat = 160
    private static let gutter: CGFloat = 34

    var body: some View {
        let window = model.notesWindow
        let rows = Self.rows(for: roll)
        Canvas { context, size in
            draw(in: &context, size: size, window: window, rows: rows)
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

    private func draw(
        in context: inout GraphicsContext, size: CGSize, window: ClosedRange<Double>,
        rows: ClosedRange<Int>
    ) {
        let span = max(window.upperBound - window.lowerBound, 0.001)
        let width = size.width - Self.gutter
        let rowHeight = size.height / CGFloat(rows.count)
        func x(_ seconds: Double) -> CGFloat {
            Self.gutter + CGFloat((seconds - window.lowerBound) / span) * width
        }
        func y(_ midi: Int) -> CGFloat {
            CGFloat(rows.upperBound - midi) * rowHeight
        }
        // Each C heard, named in the gutter.
        let shift = model.keyShift.semitones
        for midi in rows where (midi + shift).isMultiple(of: 12) {
            let line = Path(
                CGRect(x: Self.gutter, y: y(midi) + rowHeight - 0.5, width: width, height: 0.5))
            context.fill(line, with: .color(.secondary.opacity(0.4)))
            context.draw(
                Text(model.heardKey.name(ofNote: midi)).font(.caption2).foregroundStyle(.secondary),
                at: CGPoint(x: 2, y: y(midi) + rowHeight / 2), anchor: .leading)
        }
        let position = model.positionSeconds
        for note in roll.notes where note.end > window.lowerBound && note.start < window.upperBound
        {
            guard rows.contains(note.midi) else { continue }
            let rect = CGRect(
                x: max(x(note.start), Self.gutter), y: y(note.midi) + 1,
                width: max(x(note.end) - max(x(note.start), Self.gutter), 2),
                height: max(rowHeight - 2, 2))
            let sounding = note.start <= position && position < note.end
            let opacity = sounding ? 1 : 0.35 + 0.5 * Double(note.strength)
            context.fill(
                Path(roundedRect: rect, cornerRadius: 2),
                with: .color(.accentColor.opacity(opacity)))
        }
        let line = Path(CGRect(x: x(position) - 0.5, y: 0, width: 1, height: size.height))
        context.fill(line, with: .color(.primary))
    }

    /// The notes in view, for VoiceOver.
    private func summary(_ window: ClosedRange<Double>) -> String {
        let names = roll.notes.filter { $0.end > window.lowerBound && $0.start < window.upperBound }
            .prefix(12).map { model.heardKey.name(ofNote: $0.midi) }
        return names.isEmpty ? "No notes in view" : names.joined(separator: ", ")
    }
}

#Preview("The guitar's notes") {
    let model = PlayerModel.preview()
    model.noteRolls[.other] = PlayerModel.previewNoteRoll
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

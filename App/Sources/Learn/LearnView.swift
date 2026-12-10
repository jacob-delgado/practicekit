import Journal
import Library
import Practice
import SwiftUI
import Theory

/// Theory and cards: the circle of fifths and the chosen key beside it, the
/// key on the fretboard, a flash card, and the lessons, on one page.
struct LearnView: View {
    @Environment(ScaleListener.self) private var listener
    @Bindable var model: LearnModel
    let person: Person?
    /// The library's songs, for "Your songs with these notes".
    var songs: [Song] = []
    /// Opens a song.
    var openSong: (Song) -> Void = { _ in }
    /// Sets Today's scale and opens Today.
    var practice: (Drill) -> Void = { _ in }
    /// Each song's likely key, read from beside it once per visit.
    @State private var songKeys: [Song.ID: ModalScale] = [:]

    /// The page's width, which decides where the card goes.
    @State private var width: CGFloat = 0
    /// The circle's size: larger for modes, whose names sit round it.
    private var circleSize: CGFloat { model.showing == .modes ? 360 : 280 }
    /// Wide enough for the circle, the key's text and the card side by side.
    private var besideWidth: CGFloat { circleSize + 24 + 220 + 24 + 280 }
    /// Wide enough for the circle and the key's text side by side.
    private var pairWidth: CGFloat { circleSize + 24 + 220 }

    /// The outer layout (the pair, then the card) and the inner one (the
    /// circle, then the key's text), each a row or a column by width.
    private var layouts: (AnyLayout, AnyLayout) {
        let row = AnyLayout(HStackLayout(alignment: .top, spacing: 24))
        let column = AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
        if width >= besideWidth { return (row, row) }
        return (column, width >= pairWidth ? row : column)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Theory and Cards").font(.pageTitle)
                // Side by side on a wide window; the card under the circle
                // and the key on a medium one; all three stacked on a 13-inch
                // laptop's smallest window, so nothing is squeezed or cut off.
                let (outer, inner) = layouts
                outer {
                    inner {
                        circle
                        panel
                            .frame(minWidth: 220, maxWidth: .infinity, alignment: .leading)
                    }
                    FlashCard(model: model)
                        .frame(width: 280)
                }
                // The picker beside the title, or under it when five views
                // don't fit beside it, or a column of choices when they
                // don't fit in a row at all.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        neckTitle.fixedSize()
                        Spacer()
                        neckPicker.pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        neckTitle
                        neckPicker.pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        neckTitle
                        neckPicker.pickerStyle(.radioGroup)
                    }
                }
                board
                Text(model.neckLegend).fixedSize(horizontal: false, vertical: true)
                Lessons(model: model)
            }
            .padding(24)
        }
        // The window's width, not the page's: a page measured from its own
        // content grows to fit whatever it laid out last.
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width - 48
        } action: {
            width = $0
        }
        // The page's two views, switched where a Mac app switches views:
        // the toolbar, and the View menu.
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker(
                    "Show", selection: Binding(get: { model.showing }, set: { model.show($0) })
                ) {
                    ForEach(LearnModel.Showing.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Keys, or the modes each key holds")
            }
        }
        .focusedSceneValue(\.theory, model)
        .task(id: person?.id) { model.refresh(for: person) }
        .task(id: songs.map(\.id)) {
            songKeys = songs.reduce(into: [:]) { keys, song in
                keys[song.id] = SongKey.likely(forSongIn: song.folder)
            }
        }
    }

    private var shownName: String {
        model.showing == .keys ? model.key.name : model.modal.name
    }

    @ViewBuilder
    private var circle: some View {
        switch model.showing {
        case .keys:
            CircleOfFifths(selected: model.key) { model.choose($0) }
                .frame(width: circleSize, height: circleSize)
        case .modes:
            VStack(spacing: 4) {
                ModeCircle(
                    modal: model.modal, chooseHome: { model.chooseHome($0) },
                    choose: { model.choose($0) }
                )
                .frame(width: circleSize, height: circleSize)
                Text(
                    "Around the arc the notes stay and home moves: one place clockwise is one mode darker. Along the row of modes home stays and one note moves: one mode darker shares its notes with the key one step counterclockwise."
                )
                .font(.callout)
                .frame(width: circleSize)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch model.showing {
        case .keys:
            KeyDetail(
                model: model,
                songs: songs.compactMap { song in
                    songKeys[song.id].flatMap { key in
                        key.parent.tonic == model.key.tonic ? (song, key) : nil
                    }
                },
                openSong: openSong)
        case .modes:
            ModePanel(model: model, practice: practice)
        }
    }

    private var neckTitle: some View {
        Text("\(shownName) on the neck").font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var neckPicker: some View {
        Picker("Show", selection: $model.neckView) {
            ForEach(model.neckChart.views) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
    }

    private var board: some View {
        let dots = model.boardDots
        let places = { (marks: Set<NeckChart.Mark>) in
            Set(dots.filter { marks.contains($0.mark) }.map { "\($0.note.string)-\($0.note.fret)" })
        }
        return FretboardView(
            notes: dots.filter { $0.mark != .rest }.map(\.note),
            faded: dots.filter { $0.mark == .rest }.map(\.note), frets: 0...12,
            summary:
                "Fretboard: the notes of \(shownName), frets 0 to 12, showing \(model.neckView.rawValue.lowercased()); click a note to hear it",
            labels: Dictionary(
                uniqueKeysWithValues: dots.map { ("\($0.note.string)-\($0.note.fret)", $0.label) }),
            marked: places([.changed]), modeNotes: model.modal.changes.count,
            squared: places([.added]),
            pentatonic: model.modal.fromPentatonic?.name, showsKey: true,
            play: { model.play(note: $0) }
        )
        // The targets follow the backing chord: read it as the bars go by.
        .task(id: model.neckView == .targets && listener.sound.hasChords) {
            while model.neckView == .targets, listener.sound.hasChords, !Task.isCancelled {
                let now = listener.chordNow()
                if now != model.chordNow { model.chordNow = now }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if model.chordNow != nil { model.chordNow = nil }
        }
    }
}

/// The page as the window's detail shows it, `width` by `height`, with
/// no one practicing and no sound.
@MainActor
private func learnPreview(
    _ model: LearnModel, width: CGFloat = 1100, height: CGFloat = 900
) -> some View {
    LearnView(model: model, person: nil)
        .environment(ScaleListener(offline: true))
        .environment(MetronomeModel(offline: true))
        .frame(width: width, height: height)
}

/// G Mixolydian in the Modes view, its notes from the pentatonic on the
/// neck.
@MainActor
private func mixolydianFromPentatonic() -> LearnModel {
    let model = LearnModel.preview()
    model.show(.modes)
    model.chooseMode(.mixolydian)
    model.neckView = .fromPentatonic
    return model
}

#Preview("Keys, a wide window") {
    learnPreview(.preview())
}

#Preview("Keys, a wide window, dark") {
    learnPreview(.preview())
        .preferredColorScheme(.dark)
}

#Preview("Keys, a medium window: the card under") {
    learnPreview(.preview(), width: 760, height: 1100)
}

// The smallest window (760) less the sidebar as it opens (240).
#Preview("Keys, the smallest window: all stacked") {
    learnPreview(.preview(), width: 520, height: 1500)
}

#Preview("Modes, from the pentatonic") {
    learnPreview(mixolydianFromPentatonic(), height: 1300)
}

#Preview("Modes, from the pentatonic, dark") {
    learnPreview(mixolydianFromPentatonic(), height: 1300)
        .preferredColorScheme(.dark)
}

#Preview("Modes, the smallest window") {
    learnPreview(mixolydianFromPentatonic(), width: 520, height: 1900)
}

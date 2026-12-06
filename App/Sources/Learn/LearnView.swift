import Journal
import Library
import Practice
import SwiftUI
import Theory

/// Theory and cards: the circle of fifths and the chosen key beside it, the
/// key on the fretboard, a flash card, and the lessons, on one page.
struct LearnView: View {
    @Bindable var model: LearnModel
    let person: Person?
    /// The library's songs, for "Your songs in this key".
    var songs: [Song] = []
    /// Opens a song.
    var openSong: (Song) -> Void = { _ in }
    /// Each song's key, read from beside it once per visit.
    @State private var keys: [Song.ID: SongKey] = [:]

    /// The page's width, which decides where the card goes.
    @State private var width: CGFloat = 0
    /// Wide enough for the circle, the key's text and the card side by side.
    private static let besideWidth: CGFloat = 280 + 24 + 220 + 24 + 280
    /// Wide enough for the circle and the key's text side by side.
    private static let pairWidth: CGFloat = 280 + 24 + 220

    /// The outer layout (the pair, then the card) and the inner one (the
    /// circle, then the key's text), each a row or a column by width.
    private var layouts: (AnyLayout, AnyLayout) {
        let row = AnyLayout(HStackLayout(alignment: .top, spacing: 24))
        let column = AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
        if width >= Self.besideWidth { return (row, row) }
        return (column, width >= Self.pairWidth ? row : column)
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
                        CircleOfFifths(selected: model.key) { model.choose($0) }
                            .frame(width: 280, height: 280)
                        KeyDetail(
                            model: model,
                            songs: songs.filter {
                                keys[$0.id]?.circleTonic == model.key.tonic.value
                            },
                            openSong: openSong
                        )
                        .frame(minWidth: 220, maxWidth: .infinity, alignment: .leading)
                    }
                    FlashCard(model: model)
                        .frame(width: 280)
                }
                HStack {
                    Text("\(model.key.name) on the neck").font(.headline)
                    Spacer()
                    Picker("Show", selection: $model.neckView) {
                        ForEach(LearnModel.NeckView.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                FretboardView(
                    notes: model.boardNotes, frets: 0...12,
                    summary:
                        "Fretboard: the notes of \(model.key.name), frets 0 to 12; click a note to hear it",
                    labels: model.boardLabels, play: { model.play(note: $0) })
                Lessons(model: model)
            }
            .padding(24)
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width - 48
            } action: {
                width = $0
            }
        }
        .task(id: person?.id) { model.refresh(for: person) }
        .task(id: songs.map(\.id)) {
            keys = songs.reduce(into: [:]) { keys, song in
                keys[song.id] = SongKey.load(from: song.folder)
            }
        }
    }
}

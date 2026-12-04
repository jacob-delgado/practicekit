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
                    Picker("Show", selection: $model.mode) {
                        ForEach(LearnModel.Mode.allCases) { Text($0.rawValue).tag($0) }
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

/// Twelve major keys round the outside, their relative minors inside; each
/// is a button that chooses the key and plays its chord.
private struct CircleOfFifths: View {
    let selected: Key
    let choose: (Key) -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            ZStack {
                Circle().strokeBorder(.quaternary, lineWidth: 1)
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.2)
                ForEach(Array(Key.circle.enumerated()), id: \.offset) { index, key in
                    let angle = Angle.degrees(Double(index) * 30 - 90)
                    keyButton(
                        key, label: key.tonicName, also: key.enharmonic?.tonicName, minor: false
                    )
                    .position(point(center, radius: size * 0.41, angle))
                    keyButton(
                        key, label: key.relativeMinorName + "m",
                        also: key.enharmonic.map { $0.relativeMinorName + "m" }, minor: true
                    )
                    .position(point(center, radius: size * 0.25, angle))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Circle of fifths")
    }

    private func point(_ center: CGPoint, radius: CGFloat, _ angle: Angle) -> CGPoint {
        CGPoint(
            x: center.x + radius * cos(angle.radians), y: center.y + radius * sin(angle.radians))
    }

    /// A key on the circle; where the same notes are also written the other
    /// way (F♯ and G♭), that spelling sits small beneath it.
    private func keyButton(_ key: Key, label: String, also: String?, minor: Bool) -> some View {
        let isSelected = key == selected
        return Button {
            choose(key)
        } label: {
            VStack(spacing: -2) {
                Text(label)
                    .font(minor ? .caption.weight(.medium) : .callout.weight(.semibold))
                if let also {
                    Text(also).font(.system(size: minor ? 8 : 9, weight: .medium))
                        .foregroundStyle(
                            isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
                }
            }
            .frame(
                width: minor ? 34 : 40, height: also == nil ? (minor ? 26 : 32) : (minor ? 30 : 38)
            )
            .background(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .capsule)
            .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            minor
                ? "\(key.relativeMinorName) minor, relative of \(key.name)"
                    + (also.map { ", also written \($0.dropLast()) minor" } ?? "")
                : key.name + (also.map { ", also written \($0) major" } ?? "")
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The chosen key: its signature, relative minor, neighbors and chords.
private struct KeyDetail: View {
    let model: LearnModel
    /// The person's songs whose key guess is this key or its relative minor.
    let songs: [Song]
    let openSong: (Song) -> Void

    var body: some View {
        let key = model.key
        VStack(alignment: .leading, spacing: 12) {
            Text(key.name).font(.system(.title, design: .serif, weight: .bold))
            Text(
                "\(signature(key)). Relative minor \(key.relativeMinorName) minor. Neighbors \(named(key.neighbors.subdominant)) and \(named(key.neighbors.dominant))."
            )
            .fixedSize(horizontal: false, vertical: true)
            if !songs.isEmpty {
                Text("Your songs in this key").font(.headline)
                ForEach(songs) { song in
                    Button(song.name) { openSong(song) }
                        .buttonStyle(.link)
                }
            }
            Text("Its chords").font(.headline)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 44)), count: 4), spacing: 8
            ) {
                ForEach(Array(key.chords.enumerated()), id: \.offset) { index, chord in
                    Button {
                        model.play(chord: chord)
                    } label: {
                        VStack(spacing: 0) {
                            Text(Key.numerals[index]).font(.caption).foregroundStyle(.secondary)
                            Text(key.symbol(chord)).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel("\(Key.numerals[index]): \(key.symbol(chord))")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Chords in \(key.name)")
            HStack {
                Button("Play the Scale") { model.playScale() }
                Button("Play I, IV, V, I") { model.playCadence() }
            }
        }
    }

    /// A neighbor's name, with the circle's spelling when it's written the
    /// other way: "C♯ major (the same notes as D♭ major)".
    private func named(_ key: Key) -> String {
        let circle = Key(key.tonic)
        return circle == key ? key.name : "\(key.name) (the same notes as \(circle.name))"
    }

    private func signature(_ key: Key) -> String {
        let count = abs(key.accidentals)
        if count == 0 { return "No sharps or flats" }
        return "\(count) \(key.usesFlats ? "flat" : "sharp")\(count == 1 ? "" : "s")"
    }
}

/// One flash card: question, Play the Sound, then the answer and whether
/// you knew it. Return shows the answer and then means I Knew It; Delete
/// means Not Yet.
private struct FlashCard: View {
    @Bindable var model: LearnModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Deck", selection: $model.deck) {
                ForEach(LearnModel.Deck.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if let card = model.currentCard {
                Text("\(card.deck.rawValue), box \(model.box(of: card))")
                    .font(.caption).foregroundStyle(.secondary)
                Text(card.prompt).font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Button("Play the Sound", systemImage: "speaker.wave.2") { model.playCard() }
                if model.isShowingAnswer {
                    Text(card.answer).font(.title2.weight(.bold))
                    HStack {
                        Button("Not Yet") { model.answer(knewIt: false) }
                            .keyboardShortcut(.delete, modifiers: [])
                        Button("I Knew It") { model.answer(knewIt: true) }
                            .keyboardShortcut(.defaultAction)
                    }
                } else {
                    Button("Show Answer") { model.showAnswer() }
                        .keyboardShortcut(.defaultAction)
                }
            } else {
                Text(
                    model.deck == .due
                        ? "Nothing is due. Choose This Key or Fretboard to learn new cards."
                        : "No cards here yet."
                )
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Flash card")
    }
}

/// The lessons as a strip, and the chosen lesson's text.
private struct Lessons: View {
    @Bindable var model: LearnModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lessons").font(.headline)
            // Rows that wrap to the window's width, not a sideways scroller:
            // its scroll bar is hidden on a trackpad, so later lessons would
            // sit unseen past a small window's edge.
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 240), spacing: 8, alignment: .leading)],
                alignment: .leading, spacing: 4
            ) {
                Group {
                    ForEach(Array(LearnModel.lessons.enumerated()), id: \.offset) { index, lesson in
                        Button {
                            model.lesson = index
                        } label: {
                            Text("\(index + 1). \(lesson.title)")
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(
                                    index == model.lesson
                                        ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear),
                                    in: .rect(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(index == model.lesson ? .isSelected : [])
                    }
                }
            }
            Text(LearnModel.lessons[model.lesson].text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

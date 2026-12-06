import Library
import SwiftUI
import Theory

/// The chosen key: its signature, relative minor, neighbors and chords.
struct KeyDetail: View {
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
                Button("Show Its Modes") { model.show(.modes) }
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

#Preview("G major") {
    KeyDetail(model: LearnModel(journal: nil, silent: true), songs: [], openSong: { _ in })
        .frame(width: 280)
        .padding()
}

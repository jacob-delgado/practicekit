import AudioEngine
import Library
import SwiftUI
import Theory

/// The chosen key, major or minor: its signature, the key on the circle's
/// other ring, its neighbors and its chords, all from its own home.
struct KeyDetail: View {
    @Bindable var model: LearnModel
    /// The person's songs made of this key's notes, each with its own key:
    /// this key, its relative major or minor, or one of its modes.
    let songs: [(song: Song, key: ModalScale)]
    /// The person's songs at home on this key's tonic with other notes: G
    /// Mixolydian or G minor beside G major.
    var homeSongs: [(song: Song, key: ModalScale)] = []
    let openSong: (Song) -> Void
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    /// The song lists shown in full, by heading.
    @State private var showingAll: Set<String> = []

    /// Songs a list shows before *Show All*, so the chords and their
    /// buttons stay on the first screen above a long library.
    private static let shortList = 5

    var body: some View {
        let key = model.key
        let shown = model.modal
        VStack(alignment: .leading, spacing: 12) {
            Text(shown.everydayName).paneTitleStyle()
            // The circle writes the chosen spelling, so the other is
            // chosen here.
            if let other = key.enharmonic {
                let otherName = other.scale(on: model.ring).everydayName
                Button("Also written \(otherName)") { model.choose(other, on: model.ring) }
                    .buttonStyle(.link)
                    .help(
                        "Show the same notes written \(other.usesFlats ? "with flats" : "with sharps")"
                    )
                    .accessibilityLabel(Spelling.spoken("Also written \(otherName)"))
            }
            Text(key.summary(on: model.ring))
                .fixedSize(horizontal: false, vertical: true)
            ChordsHeading(sevenths: $model.sevenths)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(minimum: 44)), count: 4), spacing: 8
            ) {
                ForEach(shown.chords(sevenths: model.sevenths), id: \.numeral) { chord in
                    Button {
                        model.play(chord: chord.chord)
                    } label: {
                        VStack(spacing: 0) {
                            Text(chord.numeral).font(.caption)
                            Text(chord.name).fontWeight(.semibold)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .accessibilityLabel(chord.spoken)
                    .help(chord.help)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Spelling.spoken("Chords in \(shown.everydayName)"))
            // Wrapping like words, so a narrow panel never cuts a button short.
            FlowLayout(spacing: 8) {
                hearScale
                Button(
                    "Hear \(cadence.map(\.name).joined(separator: ", "))", systemImage: "play.fill"
                ) {
                    model.playCadence()
                }
                .help(
                    "\(cadence.map(\.numeral).joined(separator: ", ")): home, away and home again"
                )
                .accessibilityLabel(
                    "Hear "
                        + cadence.map { Spelling.spoken(chord: $0.chord, as: $0.name) }
                        .joined(separator: ", "))
                // Named for what it is, beside the cadence's chords, as two
                // buttons of chords read as the same thing twice; its
                // chords are in its help tag and VoiceOver label.
                if let loop = model.modal.fourChordLoop {
                    Button("Hear the Four-Chord Loop", systemImage: "play.fill") {
                        model.play(chords: loop)
                    }
                    .help(
                        "\(Self.list(loop.map(\.name))) (\(loop.map(\.numeral).joined(separator: ", "))): the loop of four chords so many songs ride"
                    )
                    .accessibilityLabel(
                        "Hear the four-chord loop: "
                            + loop.map { Spelling.spoken(chord: $0.chord, as: $0.name) }
                            .joined(separator: ", "))
                }
                Button("Show Its Modes") { model.showView(.modes) }
            }
            // Each with where to end its phrases, as a mode of the key rests
            // elsewhere.
            songList(
                "Your songs that use \(shown.everydayName)’s notes", songs,
                fits: key.boxThatFitsItsSongs
            ) {
                $0.listed(under: shown)
            }
            // Each with the notes it plays instead of the key's, as the
            // heading alone read as a second list of the same songs.
            songList("Your other songs on \(shown.notes[0])", homeSongs) {
                $0.named(beside: shown) ?? $0.everydayName
            }
        }
        .modifier(
            SharesTheClick(listener: listener, metronome: metronome, leaving: .soundOf(hearable))
        )
        // Another key, or the minor at its place, plays its own scale, if
        // the scale was playing.
        .onChange(of: shown) {
            guard listener.sound != .silent, listener.scale != hearable else { return }
            listener.play(listener.sound, of: hearable, click: metronome)
        }
    }

    /// The key's major or minor, as the scale player plays it.
    private var hearable: Hearable { Hearable(model.modal) }

    /// The key's scale over a drone, through the player the Modes view's
    /// scale uses: in time with its own click, which it borrows from the
    /// bar, so two clicks never sound at two tempos.
    private var hearScale: some View {
        let hearing = listener.sound == .alone(yardstick: false)
        return Button(
            hearing ? "Stop the Scale" : "Hear the Scale over a Drone",
            systemImage: hearing ? "stop.fill" : "play.fill"
        ) {
            listener.play(
                hearing ? .silent : .alone(yardstick: false), of: hearable, click: metronome)
        }
        // "Drone" said, as the Modes view's checkbox says it.
        .help("Up and down over a steady \(Spelling.played(model.modal.notes[0]))")
    }

    /// `listed` under `heading`, with what `fits` over all of them if
    /// said, each a link that opens it, its key as `described` says it
    /// after its name, the first few until *Show All*; nothing when there
    /// are none.
    @ViewBuilder
    private func songList(
        _ heading: String, _ listed: [(song: Song, key: ModalScale)], fits: String? = nil,
        described: @escaping (ModalScale) -> String
    )
        -> some View
    {
        if !listed.isEmpty {
            let all = showingAll.contains(heading)
            Text(heading).font(.headline).fixedSize(horizontal: false, vertical: true)
            if let fits {
                Text(fits).fixedSize(horizontal: false, vertical: true)
            }
            let shown = all ? listed : Array(listed.prefix(Self.shortList))
            ForEach(shown, id: \.song.id) { song, songKey in
                Button {
                    openSong(song)
                } label: {
                    Text("\(song.name) (\(described(songKey)))")
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .buttonStyle(.link)
            }
            if listed.count > Self.shortList, !all {
                Button("Show All \(listed.count)") { showingAll.insert(heading) }
                    .buttonStyle(.link)
                    .accessibilityLabel(Spelling.spoken("Show all \(listed.count) of \(heading)"))
            }
        }
    }

    /// Home, away and home again, as the chord row writes them: I, IV, V,
    /// I ("C", "F", "G", "C"), or a minor's i, iv, V7, i ("Em", "Am", "B7",
    /// "Em"), its V borrowed from the major on its home.
    private var cadence: [ModeChord] { model.cadence }

    /// `names` as a sentence lists them: "G, D, Em and C".
    private static func list(_ names: [String]) -> String {
        guard let last = names.last, names.count > 1 else { return names.joined() }
        return names.dropLast().joined(separator: ", ") + " and " + last
    }
}

/// The chosen key `key` on `ring` beside the circle, `width` wide (the
/// panel's width in a medium window, unless said), with `songs` in it and
/// `sound` already playing, silently, its chords as sevenths if said.
@MainActor
private func keyDetailPreview(
    _ key: Key, on ring: Key.Ring = .major, songs: [(Song, ModalScale)] = [],
    playing sound: StepSound = .silent, sevenths: Bool = false, width: CGFloat = 420
) -> some View {
    let model = LearnModel.preview()
    model.choose(key, on: ring)
    model.sevenths = sevenths
    let keyed = songs.map { (song: $0, key: $1) }
    let listener = ScaleListener(offline: true, pitchOfA: { .standard })
    let metronome = MetronomeModel(offline: true)
    listener.play(sound, of: Hearable(key.scale(on: ring)), click: metronome)
    return KeyDetail(
        model: model, songs: keyed.filter { $0.key.playsTheNotes(of: key) },
        homeSongs: keyed.filter { $0.key.sharesOnlyTheHome(of: key.scale(on: ring)) },
        openSong: { _ in }
    )
    .environment(listener)
    .environment(metronome)
    .frame(width: width, alignment: .leading)
    .padding()
}

#Preview("G major, no songs in it") {
    keyDetailPreview(Key(PitchClass(7)))
}

#Preview("G major, your songs in it and at home on G") {
    keyDetailPreview(
        Key(PitchClass(7)),
        songs: [
            (PreviewLibrary.typicalSong, ModalScale(home: PitchClass(4), mode: .aeolian)),
            (PreviewLibrary.longTitleSong, ModalScale(home: PitchClass(2), mode: .mixolydian)),
            (PreviewLibrary.lessFamiliarSong, ModalScale(home: PitchClass(7), mode: .mixolydian)),
            (PreviewLibrary.stemsDeletedSong, ModalScale(home: PitchClass(7), mode: .aeolian)),
        ])
}

#Preview("E minor, your songs in it and at home on E") {
    keyDetailPreview(
        Key(PitchClass(7)), on: .relativeMinor,
        songs: [
            (PreviewLibrary.typicalSong, ModalScale(home: PitchClass(4), mode: .aeolian)),
            (PreviewLibrary.lessFamiliarSong, ModalScale(home: PitchClass(4), mode: .dorian)),
        ])
}

#Preview("E minor, sevenths") {
    keyDetailPreview(Key(PitchClass(7)), on: .relativeMinor, sevenths: true)
}

#Preview("D♯ minor: a neighbor written the other way") {
    keyDetailPreview(Key(PitchClass(6)), on: .relativeMinor)
}

#Preview("G major, its scale playing") {
    keyDetailPreview(Key(PitchClass(7)), playing: .alone(yardstick: false))
}

#Preview("C major: no sharps or flats") {
    keyDetailPreview(Key(PitchClass(0)))
}

#Preview("F♯ major: a neighbor written the other way") {
    keyDetailPreview(Key(PitchClass(6)))
}

#Preview("C♯ major: its V chord G♯, its key A♭") {
    keyDetailPreview(Key(named: "C♯") ?? Key(PitchClass(1)))
}

#Preview("G major, at the panel's narrowest") {
    keyDetailPreview(
        Key(PitchClass(7)),
        songs: [(PreviewLibrary.longTitleSong, ModalScale(home: PitchClass(7), mode: .ionian))],
        width: 220)
}

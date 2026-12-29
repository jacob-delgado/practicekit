import AudioEngine
import Library
import PracticeVocabulary
import SwiftUI
import Theory

/// Play's "Play along with" row: the choice, then its own controls.
struct PlayAlongView: View {
    @Bindable var model: PlayAlongModel
    /// The songs that can play.
    let songs: [Song]
    /// Opens a song with its guitar part off, to play it yourself.
    let playSong: (Song) -> Void
    /// Asks for songs to import, when there are none.
    let importSongs: () -> Void
    @State private var chosenSong: Song.ID?
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The label above, and short choices: a segmented control makes
            // every segment as wide as the widest, and five of "Drum Groove"
            // beside a label didn't fit a 13-inch laptop's smallest window.
            Text("Play along with").fontWeight(.medium)
            Picker("Play along with", selection: $model.choice) {
                ForEach(PlayAlongModel.Choice.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            // Not fixed at its natural width: five segments as wide as
            // "Metronome" left 3 points to spare in the smallest window at 2x
            // and ran 7 past it at 1x. A modest ideal width keeps it from
            // setting the window's minimum; at the smallest it gives up a few
            // points instead.
            .frame(minWidth: 320, idealWidth: 400, maxWidth: 480, alignment: .leading)
            // Segmented rather than pop-up pickers: every choice in view, and
            // the audit finds no action on a SwiftUI pop-up button.
            switch model.choice {
            case .nothing:
                EmptyView()
            case .metronome:
                Button("Show Metronome", systemImage: "metronome") {
                    openWindow(id: "metronome")
                }
            case .drone:
                // Both names of a black key where they fit; where not, each
                // named as its key is written (E♭ and B♭, not D♯ and A♯).
                ViewThatFits(in: .horizontal) {
                    droneKeys(named: Self.droneName)
                    droneKeys { Key($0).tonicName }
                }
                Text(Self.droneCaption).fixedSize(horizontal: false, vertical: true)
                startButton
            case .song:
                songPicker
            case .groove:
                Picker("Style", selection: $model.grooveStyle) {
                    ForEach(DrumGroove.Style.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                HStack(spacing: 16) {
                    PlusMinus(
                        names: .init(fewer: "Slower", more: "Faster"), value: $model.grooveBPM,
                        range: PlayAlongModel.bpmRange
                    ) {
                        TempoField(bpm: $model.grooveBPM, range: PlayAlongModel.bpmRange)
                    }
                    .fixedSize()
                    startButton
                }
            }
            if let problem = model.problem {
                TintedIconLabel.problem(problem)
            }
        }
        .onDisappear { model.stop() }
    }

    /// The songs, and the one to play along with, guitar part off.
    @ViewBuilder
    private var songPicker: some View {
        if songs.isEmpty {
            HStack {
                Text("Import a song to play along with it.")
                Button("Import Songs…", action: importSongs)
            }
        } else {
            List(songs, selection: $chosenSong) { song in
                Text(song.name).tag(song.id)
            }
            .frame(maxWidth: 360, minHeight: 90, maxHeight: 140)
            .accessibilityLabel("Songs to play along with")
            Button("Play with the Guitar Part Off", systemImage: "play.fill") {
                if let song = songs.first(where: { $0.id == chosenSong }) { playSong(song) }
            }
            .help(Stem.noGuitarSaid + " Play the part yourself.")
            .disabled(chosenSong == nil)
        }
    }

    private var startButton: some View {
        Button(
            model.isPlaying ? "Stop \(model.choice.rawValue)" : "Start \(model.choice.rawValue)",
            systemImage: model.isPlaying ? "stop.fill" : "play.fill"
        ) {
            model.toggle()
        }
    }

    /// What a drone is for, which its name doesn't say.
    static let droneCaption =
        "The drone holds a home note and its fifth. Choose the home note of the key or mode "
        + "you're playing (G for G Mixolydian), then play a scale over it slowly and hear how "
        + "each note sounds against home."

    /// The twelve drone keys, as segments named by `name`.
    private func droneKeys(named name: @escaping (PitchClass) -> String) -> some View {
        Picker("Key", selection: $model.droneKey) {
            ForEach(0..<12, id: \.self) { value in
                Text(name(PitchClass(value))).tag(PitchClass(value))
            }
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    /// "E", or both names of a black key, "C♯/D♭": a song in C♯ minor
    /// and one in D♭ major find their note either way.
    private static func droneName(_ pitch: PitchClass) -> String {
        let sharp = pitch.name(flats: false)
        let flat = pitch.name(flats: true)
        return sharp == flat ? sharp : "\(sharp)/\(flat)"
    }
}

#Preview("Nothing to play along with") {
    PlayAlongView(
        model: PlayAlongModel(offline: true, pitchOfA: { .standard }), songs: [],
        playSong: { _ in }, importSongs: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("A drone in E") {
    let model = PlayAlongModel(offline: true, pitchOfA: { .standard })
    model.choice = .drone
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("A drone in E, narrow") {
    let model = PlayAlongModel(offline: true, pitchOfA: { .standard })
    model.choice = .drone
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 560, alignment: .leading)
        .padding()
}

#Preview("A drum groove playing") {
    let model = PlayAlongModel(offline: true, pitchOfA: { .standard })
    model.choice = .groove
    model.toggle()
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("A drum groove that couldn't start") {
    let model = PlayAlongModel(
        offline: true, pitchOfA: { .standard }, choice: .groove, state: .couldNotStart)
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Songs to play along with") {
    let model = PlayAlongModel(offline: true, pitchOfA: { .standard })
    model.choice = .song
    return PlayAlongView(
        model: model, songs: PreviewLibrary.playableSongs, playSong: { _ in }, importSongs: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("No songs to play along with") {
    let model = PlayAlongModel(offline: true, pitchOfA: { .standard })
    model.choice = .song
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

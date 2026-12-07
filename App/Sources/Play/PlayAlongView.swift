import AudioEngine
import Library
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
                Picker("Key", selection: $model.droneKey) {
                    ForEach(0..<12, id: \.self) { value in
                        // Named as the key is: E♭ and B♭, not D♯ and A♯.
                        Text(Key(PitchClass(value)).tonicName).tag(PitchClass(value))
                    }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                startButton
            case .song:
                songPicker
            case .groove:
                Picker("Groove", selection: $model.grooveStyle) {
                    ForEach(DrumGroove.Style.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                HStack(spacing: 16) {
                    HStack(spacing: 4) {
                        TempoField(bpm: $model.grooveBPM, range: PlayAlongModel.bpmRange)
                        Stepper(
                            "Tempo", value: $model.grooveBPM, in: PlayAlongModel.bpmRange, step: 1
                        )
                        .labelsHidden()
                    }
                    .fixedSize()
                    startButton
                }
            }
            if let problem = model.problem {
                Text(problem).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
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
}

#Preview("Nothing to play along with") {
    PlayAlongView(
        model: PlayAlongModel(offline: true), songs: [], playSong: { _ in }, importSongs: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("A drone in E") {
    let model = PlayAlongModel(offline: true)
    model.choice = .drone
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("A drum groove playing") {
    let model = PlayAlongModel(offline: true)
    model.choice = .groove
    model.toggle()
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

#Preview("Songs to play along with") {
    let model = PlayAlongModel(offline: true)
    model.choice = .song
    return PlayAlongView(
        model: model, songs: PreviewLibrary.playableSongs, playSong: { _ in }, importSongs: {}
    )
    .frame(width: 720, alignment: .leading)
    .padding()
}

#Preview("No songs to play along with") {
    let model = PlayAlongModel(offline: true)
    model.choice = .song
    return PlayAlongView(model: model, songs: [], playSong: { _ in }, importSongs: {})
        .frame(width: 720, alignment: .leading)
        .padding()
}

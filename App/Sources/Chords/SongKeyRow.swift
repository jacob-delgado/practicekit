import SwiftUI
import Theory

/// The song's key at the top of Choose Shapes: "Key: G Mixolydian
/// (probably)", with Confirm Key to keep the guess and Change Key… to
/// correct it.
struct SongKeyRow: View {
    let model: ChordStepModel
    @State private var isChoosing = false

    var body: some View {
        HStack {
            Text(model.keyLine ?? "Key: not known yet").font(.headline)
            if let key = model.key, !model.isKeyChosen {
                Button("Confirm Key") { model.chooseKey(key) }
                    .help("Keep \(key.everydayName) as the song's key")
            }
            Button(model.key == nil ? "Choose Key…" : "Change Key…") { isChoosing = true }
                .popover(isPresented: $isChoosing, arrowEdge: .bottom) {
                    KeyChooser(initial: model.key) { chosen in
                        if let chosen { model.chooseKey(chosen) }
                        isChoosing = false
                    }
                }
        }
    }
}

/// Choosing a song's key: its home note, and major, minor, Mixolydian or
/// Dorian.
private struct KeyChooser: View {
    /// The modes a song's key is chosen among, as they are guessed.
    private static let modes: [Mode] = [.ionian, .aeolian, .mixolydian, .dorian]

    /// The key chosen, or nil when cancelled.
    let done: (ModalScale?) -> Void
    @State private var home: Int
    @State private var mode: Mode

    init(initial: ModalScale?, done: @escaping (ModalScale?) -> Void) {
        self.done = done
        _home = State(initialValue: initial?.home.value ?? 0)
        _mode = State(initialValue: initial?.mode ?? .ionian)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The song's key").font(.headline)
            Picker("Home note", selection: $home) {
                ForEach(0..<12, id: \.self) { Text(Key(PitchClass($0)).tonicName).tag($0) }
            }
            .accessibilityLabel("Home note")
            Picker("Mode", selection: $mode) {
                ForEach(Self.modes, id: \.self) { mode in
                    Text(mode.plainName?.capitalized ?? mode.name).tag(mode)
                }
            }
            .accessibilityLabel("Mode")
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Use This Key") { done(ModalScale(home: PitchClass(home), mode: mode)) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding()
        .frame(width: 280)
    }
}

#Preview {
    KeyChooser(initial: ModalScale(home: PitchClass(7), mode: .mixolydian)) { _ in }
}

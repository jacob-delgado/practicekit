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
                .sheet(isPresented: $isChoosing) {
                    KeyChooser(initial: model.key) { chosen in
                        if let chosen { model.chooseKey(chosen) }
                        isChoosing = false
                    }
                    // A paused session disables its step, and a sheet would
                    // inherit that and trap the person in it. Choosing a key
                    // saves only the song's key, never the session's minutes
                    // or journal, so it works while paused.
                    .environment(\.isEnabled, true)
                }
        }
    }
}

/// Choosing a song's key, as Choose Scale chooses a scale: its home note,
/// and major, Mixolydian, Dorian or minor, each with what it changes.
private struct KeyChooser: View {
    /// The modes a song's key is guessed among, brightest first.
    private static let modes: [Mode] = [.ionian, .mixolydian, .dorian, .aeolian]

    /// The key chosen, or nil when cancelled.
    let done: (ModalScale?) -> Void
    @State private var home: PitchClass
    @State private var mode: Mode

    init(initial: ModalScale?, done: @escaping (ModalScale?) -> Void) {
        self.done = done
        _home = State(initialValue: initial?.home ?? PitchClass(0))
        _mode = State(initialValue: initial?.mode ?? .ionian)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Choose the Song's Key").font(.sheetTitle)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 16) {
                GridRow {
                    Text("Home note").gridColumnAlignment(.trailing)
                    HomeNotePicker(selection: $home)
                }
                GridRow {
                    Text("Mode")
                    Picker("Mode", selection: $mode) {
                        ForEach(Self.modes, id: \.self) { mode in
                            // One text, so the buttons stay one group that arrow keys move through.
                            Text("\(Self.title(mode))\n\(Text(brief(of: mode)).font(.callout))")
                                .tag(mode)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()
                    .accessibilityIdentifier("Mode")
                }
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { done(nil) }
                    .keyboardShortcut(.cancelAction)
                Button("Use This Key") { done(ModalScale(home: home, mode: mode)) }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .fixedSize()
    }

    /// "Major", "Mixolydian": the mode as the song's key line names it.
    private static func title(_ mode: Mode) -> String {
        mode.plainName?.capitalized ?? mode.name
    }

    /// What the mode changes on the chosen home note.
    private func brief(of mode: Mode) -> String {
        ModeGuide.brief(of: ModalScale(home: home, mode: mode))
    }
}

#Preview("G Mixolydian") {
    KeyChooser(initial: ModalScale(home: PitchClass(7), mode: .mixolydian)) { _ in }
}

#Preview("No key yet, dark") {
    KeyChooser(initial: nil) { _ in }
        .preferredColorScheme(.dark)
}

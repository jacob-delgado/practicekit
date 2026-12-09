import Library
import Metronome
import SwiftUI

/// Song Tempo: the song's full speed, kept as found or corrected by half,
/// double, a third or three times, or tapped along as the song plays
/// (docs/design.md, *Songs*). Return uses what is chosen.
struct TempoSheet: View {
    @Bindable var model: PlayerModel
    @Environment(TempoCorrector.self) private var corrector: TempoCorrector?
    @Environment(\.dismiss) private var dismiss
    /// The correction chosen; nil keeps the tempo there is.
    @State private var choice: TempoCorrection?
    /// The tempo tapped, once there were enough taps.
    @State private var tapped: Double?
    @State private var tapper = TapTempo(minimumTaps: TempoSheet.tapsNeeded)

    /// The taps a tempo is taken from: a few steady beats.
    static let tapsNeeded = 4

    /// The sheet for `model`'s song, opening with `choice` chosen (a tapped
    /// tempo as if just tapped), which only a preview asks for.
    init(model: PlayerModel, choice: TempoCorrection? = nil) {
        self.model = model
        _choice = State(initialValue: choice)
        if case .tapped(let bpm) = choice { _tapped = State(initialValue: bpm) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Song Tempo").font(.title2.weight(.semibold))
            Form {
                Section {
                    Picker("Tempo", selection: $choice) {
                        ForEach(choices, id: \.self) { choice in
                            Text(label(choice)).tag(choice)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    Text(explanation).font(.callout)
                    if !canCorrect {
                        Label(
                            "The tempo can't change while your practice journal isn't open: "
                                + "your runs on this song have to move with it.",
                            systemImage: "exclamationmark.triangle"
                        )
                        .font(.callout)
                    }
                }
                Section("Tap along") {
                    tapRow
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(useTitle, action: use).keyboardShortcut(.defaultAction)
                    .disabled(choice != nil && !canCorrect)
            }
        }
        .padding(20)
        .frame(width: 480)
    }

    /// Play and Tap, by Space and T, so the hands stay on the guitar, and
    /// how the tapping is going.
    private var tapRow: some View {
        HStack(spacing: 12) {
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill"
            ) { model.togglePlay() }
            .keyboardShortcut(.space, modifiers: [])
            Button("Tap", systemImage: "hand.tap", action: tap)
                .keyboardShortcut("t", modifiers: [])
            Text(tapHint).font(.callout)
        }
    }

    /// Keeping the tempo there is, then each correction it can take, then
    /// the tempo tapped once there is one.
    private var choices: [TempoCorrection?] {
        let found: [TempoCorrection?] =
            model.song.info.tempoBPM == nil ? [] : [.halve, .double, .third, .triple]
        return [nil] + found + (tapped.map { [.tapped(bpm: $0)] } ?? [])
    }

    /// "Half: 46 BPM", "As found: 92 BPM".
    private func label(_ choice: TempoCorrection?) -> String {
        let tempo = model.song.info.tempoBPM
        guard let choice else {
            guard let tempo else { return "Not found" }
            return "\(model.isTempoEstimated ? "As found" : "As it is"): \(Self.shown(tempo))"
        }
        let name =
            switch choice {
            case .halve: "Half"
            case .double: "Double"
            case .third: "A third"
            case .triple: "Three times"
            case .tapped: "Tapped"
            }
        return choice.corrected(tempo).map { "\(name): \(Self.shown($0))" } ?? name
    }

    private var explanation: String {
        let moves =
            "Your runs and tempo goals on this song move with its tempo, so a run at half speed "
            + "stays half speed."
        guard model.song.info.tempoBPM != nil else {
            return "No tempo was found in this song. Tap along to give it one: Progress measures "
                + "your runs against it."
        }
        guard model.isTempoEstimated else { return moves }
        return "Found by listening, so it can be off: often by twice or half the beat you'd tap "
            + "your foot to, or three times it in 6/8 or 12/8, where each eighth note was "
            + "counted. " + moves
    }

    private var tapHint: String {
        if tapped != nil { return "Keep tapping to steady it." }
        let left = Self.tapsNeeded - tapper.tapCount
        guard left < Self.tapsNeeded else { return "Press T with each beat as the song plays." }
        return left == 1 ? "1 more tap" : "\(left) more taps"
    }

    private func tap() {
        guard let bpm = tapper.tap(at: ProcessInfo.processInfo.systemUptime) else { return }
        tapped = bpm
        choice = .tapped(bpm: bpm)
    }

    /// Whether a tempo can be chosen: the journal is open to move the runs.
    private var canCorrect: Bool { corrector?.canCorrect == true }

    /// What Return does: use the tempo chosen, or confirm the one found.
    private var useTitle: String {
        if let bpm = choice?.corrected(model.song.info.tempoBPM) { return "Use \(Self.shown(bpm))" }
        return model.isTempoEstimated ? "Looks Right" : "Done"
    }

    private func use() {
        if let corrector, let choice {
            model.correctTempo(choice, savingWith: corrector)
        } else if let corrector, model.isTempoEstimated {
            model.confirmTempo(savingWith: corrector)
        }
        dismiss()
    }

    /// "92 BPM".
    private static func shown(_ bpm: Double) -> String { "\(Int(bpm.rounded())) BPM" }
}

#Preview("A tempo found on import") {
    TempoSheet(model: .preview()).environment(TempoCorrector.preview)
}

#Preview("Half chosen") {
    TempoSheet(model: .preview(), choice: .halve).environment(TempoCorrector.preview)
}

#Preview("Tapped along") {
    TempoSheet(model: .preview(), choice: .tapped(bpm: 96)).environment(TempoCorrector.preview)
}

#Preview("A tempo confirmed") {
    TempoSheet(model: .preview(PreviewLibrary.confirmedTempoSong))
        .environment(TempoCorrector.preview)
}

#Preview("No tempo found") {
    TempoSheet(model: .preview(PreviewLibrary.noTempoSong)).environment(TempoCorrector.preview)
}

#Preview("The journal not open") {
    TempoSheet(model: .preview(), choice: .halve).environment(TempoCorrector(journal: nil))
}

extension TempoCorrector {
    /// A corrector for previews, on a journal kept in memory.
    fileprivate static var preview: TempoCorrector {
        TempoCorrector(journal: PreviewLibrary.empty().journal)
    }
}

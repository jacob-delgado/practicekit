import AppKit
import Journal
import Library
import Metronome
import SwiftUI

/// Song Tempo: the song's full speed, kept as found or corrected by half,
/// double, a third or three times, tapped along as the song plays, or
/// typed as a tab prints it (docs/design.md, *Songs*). Return uses what is
/// chosen.
struct TempoSheet: View {
    @Bindable var model: PlayerModel
    @Environment(TempoCorrector.self) private var corrector: TempoCorrector?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage(AppSettings.settingsPane) private var settingsPane = SettingsView.Pane.general
    /// The correction chosen; nil keeps the tempo there is.
    @State private var choice: TempoCorrection?
    /// What the taps so far came to; nil before there were enough.
    @State private var heard: TapReading?
    /// What a correction moves, once read; nil while it can't be.
    @State private var moves: TempoCorrector.Moves?
    @State private var tapper = TapTempo(minimumTaps: TempoSheet.tapsNeeded)
    /// The tempo last typed or stepped to that nothing listed gives.
    @State private var typedBPM: Int?
    /// Whether the tempo is a field being typed in, whose keys the sheet's
    /// own (Space, T, Return, Escape) give way to.
    @State private var isTypingTempo = false

    /// The taps a tempo is taken from: a few steady beats.
    static let tapsNeeded = 4
    /// The taps after which a tempo has settled enough to stop.
    static let tapsSteady = 8

    /// The sheet for `model`'s song, opening with `choice` chosen (a tapped
    /// tempo as if just tapped), which only a preview asks for.
    init(model: PlayerModel, choice: TempoCorrection? = nil) {
        self.model = model
        _choice = State(initialValue: choice)
        if case .tapped(let bpm) = choice { _heard = State(initialValue: .differs(bpm: bpm)) }
        if case .typed(let bpm) = choice { _typedBPM = State(initialValue: bpm) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Song Tempo").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(
                    "The beat Progress measures your runs against. It doesn't change how fast "
                        + "the song plays: Speed does that."
                )
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Self.formInset)
            form
            VStack(alignment: .leading, spacing: 12) {
                if let moveNote {
                    Text(moveNote).fixedSize(horizontal: false, vertical: true)
                }
                buttons
            }
            .padding(.horizontal, Self.formInset)
        }
        .padding(20)
        .frame(width: 520)
        .onAppear(perform: readMoves)
    }

    /// How far a grouped form sets its boxes in: the title and buttons
    /// line up with their edges.
    static let formInset: CGFloat = 20

    private var form: some View {
        Form {
            Section("Tempo") {
                tempoRows
                if !canCorrect { journalNotOpen }
            }
            Section("Tap along") {
                tapRow
                if let speedNote { Text(speedNote) }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The tempos to choose between, or, with nothing to choose, why.
    @ViewBuilder private var tempoRows: some View {
        if choices.count > 1 {
            Picker("Tempo", selection: $choice) {
                ForEach(choices, id: \.self) { choice in
                    Text(label(choice)).tag(choice)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .disabled(!canCorrect)
        }
        Text(explanation).fixedSize(horizontal: false, vertical: true)
        typeRow
    }

    /// The tempo chosen, a BPM slower or faster, or typed as a tab or a
    /// chart prints it.
    private var typeRow: some View {
        HStack {
            Text("Printed on a tab? Click the tempo to type it.")
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PlusMinus(
                names: .init(fewer: "Lower Tempo", more: "Raise Tempo"), value: chosenBPM,
                range: TempoCorrection.songTempos
            ) {
                TempoField(bpm: chosenBPM, range: TempoCorrection.songTempos) {
                    isTypingTempo = $0
                }
            }
            .fixedSize()
        }
        .disabled(!canCorrect)
    }

    /// The tempo chosen, in BPM; setting it chooses what gives it.
    private var chosenBPM: Binding<Double> {
        Binding {
            let tempo = model.song.info.fullSpeedBPM
            return Double(choice.flatMap(songTempo.tempo(of:)) ?? tempo ?? Self.unknownTempo)
        } set: { bpm in
            let typed = songTempo.choice(typing: Int(bpm.rounded()))
            if case .typed(let bpm) = typed { typedBPM = bpm }
            choice = typed
        }
    }

    /// Where typing starts for a song with no tempo: a middling one.
    private static let unknownTempo = 100

    /// Why nothing can change, with the way to open the journal.
    private var journalNotOpen: some View {
        HStack {
            TintedIconLabel(
                title: "Your practice journal didn't open, so the tempo can't change yet.",
                systemImage: "exclamationmark.triangle.fill", tint: .yellow)
            Spacer()
            Button("Choose Library Folder…") {
                dismiss()
                settingsPane = .library
                openSettings()
            }
        }
    }

    private var buttons: some View {
        HStack {
            Spacer()
            Button(hasTempo ? "Cancel" : "Not Now") { dismiss() }
                .keyboardShortcut(isTypingTempo ? nil : .cancelAction)
            Button(action: use) { Text(useTitle).frame(minWidth: 96) }
                .keyboardShortcut(isTypingTempo ? nil : .defaultAction)
                .disabled(!canUse)
        }
    }

    /// Play and Tap Tempo, by Space and T, so the hands stay on the
    /// guitar, and how the tapping is going.
    private var tapRow: some View {
        HStack(spacing: 12) {
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill"
            ) { model.togglePlay() }
            .keyboardShortcut(isTypingTempo ? nil : KeyboardShortcut(.space, modifiers: []))
            Button("Tap Tempo", systemImage: "hand.tap", action: tap)
                .keyboardShortcut(isTypingTempo ? nil : KeyboardShortcut("t", modifiers: []))
                .disabled(!canCorrect)
            if canCorrect { Text(tapHint).fixedSize(horizontal: false, vertical: true) }
        }
        .onChange(of: model.speed) {
            tapper = TapTempo(minimumTaps: Self.tapsNeeded)
            heard = nil
        }
    }
}

extension TempoSheet {
    private var hasTempo: Bool { model.song.info.tempoBPM != nil }

    /// The song's tempo and the one found, which corrections are of.
    private var songTempo: CorrectableTempo { model.song.info.tempo }

    /// Whether a tempo can be chosen: the journal is open to move the runs.
    private var canCorrect: Bool { corrector?.canCorrect == true }

    /// The tempo there is, each correction it can take and a tempo tapped
    /// or typed that matches none of them, slowest first.
    private var choices: [TempoCorrection?] {
        let tempo = model.song.info.fullSpeedBPM
        var listed: [TempoCorrection?] = hasTempo ? [nil] : []
        listed += songTempo.offered
        switch heard {
        case .differs(let bpm), .near(_, let bpm): listed.append(.tapped(bpm: bpm))
        default: break
        }
        if let typedBPM { listed.append(.typed(bpm: typedBPM)) }
        return listed.sorted {
            ($0.flatMap(songTempo.tempo(of:)) ?? tempo ?? 0)
                < ($1.flatMap(songTempo.tempo(of:)) ?? tempo ?? 0)
        }
    }

    /// "46 BPM, half: a slower count", "92 BPM, as found".
    private func label(_ choice: TempoCorrection?) -> String {
        let tempo = model.song.info.fullSpeedBPM
        guard let choice else {
            return "\(tempo.map(Self.shown) ?? "No tempo"), "
                + (model.isTempoEstimated ? "as found" : "as it is")
        }
        let bpm = songTempo.tempo(of: choice).map(Self.shown) ?? ""
        return switch choice {
        case .asFound: "\(bpm), as found"
        case .halve: "\(bpm), half: a slower count"
        case .double: "\(bpm), double: a faster count"
        case .third: "\(bpm), a third: for a slow blues or 6/8 found in eighths"
        case .triple: "\(bpm), three times: for a fast waltz found once a bar"
        case .tapped: "\(bpm), tapped"
        case .typed: "\(bpm), typed"
        }
    }

    private var explanation: String {
        guard hasTempo else {
            return "No tempo was found in this song. Play it and press T each time your foot "
                + "lands, or type the tempo a tab prints: Progress measures your runs against it."
        }
        guard model.isTempoEstimated else {
            return "The beat you'd tap your foot to. If it isn't, choose another or tap along."
        }
        return "Found by listening, so it can be twice or half the beat you'd tap your foot "
            + "to. Not sure? Play the song and press T each time your foot lands."
    }

    /// What the correction chosen does to the runs: the best clean run's
    /// tempo before and after, in the slider's terms, once it is read.
    private var moveNote: String? {
        guard let choice, canCorrect else { return nil }
        let everything = "runs and tempo goals on this song change to match"
        guard let moves else {
            return "All \(everything): a run at 75% of full speed stays at 75%."
        }
        guard moves.moved > 0 else { return nil }
        let all = "All \(moves.moved) \(everything)."
        guard let best = moves.bestClean, let old = model.song.info.fullSpeedBPM,
            let new = songTempo.tempo(of: choice), let change = FullSpeedChange(from: old, to: new)
        else { return all }
        let share = Int((Double(best) / Double(old) * 100).rounded())
        return "Your best clean run, \(best) BPM, becomes \(change.moved(best)) BPM: still "
            + "\(share)% of full speed. " + all
    }

    /// Reads what a correction moves. One that can't be read leaves the
    /// note saying it without numbers: the correction still works, and
    /// saying why would only get in the way.
    private func readMoves() {
        do {
            moves = try corrector?.moves(ofSong: model.song)
        } catch {
            moves = nil
        }
    }

    /// What the speed does to a tempo tapped, when the song isn't playing
    /// at full speed.
    private var speedNote: String? {
        guard model.speed != 1 else { return nil }
        return "Tap what you hear at \(Int((model.speed * 100).rounded()))%: it's worked out "
            + "for full speed."
    }

    private var tapHint: String {
        let taps = tapper.tapCount
        switch heard {
        case nil:
            guard taps > 0 else { return "Press T each time your foot lands." }
            let left = Self.tapsNeeded - taps
            // Taps that don't agree yet give no tempo, however many.
            guard left > 0 else { return "Tap steadily, each time your foot lands." }
            return left == 1 ? "1 more tap" : "\(left) more taps"
        case .tooFast:
            return "Too fast for a song's beat: tap once a beat, as your foot would."
        case .tooSlow:
            return "Too slow for a song's beat: tap once a beat, as your foot would."
        case .matchesTempo:
            return "Your taps match \(label(nil))."
        case .matches(let correction):
            let faster = [.double, .triple].contains(correction)
            return "Your taps match \(label(correction))."
                + (faster ? " Sure that's your foot, not the strums?" : "")
        case .differs(let bpm), .near(_, let bpm):
            return taps >= Self.tapsSteady
                ? "\(Self.shown(bpm)) from \(taps) taps: steady, you can stop."
                : "\(Self.shown(bpm)) so far: keep tapping to steady it."
        }
    }

    private func tap() {
        let event = NSApp.currentEvent
        // A held key repeats far faster than anyone taps: only a press counts.
        if let event, event.type == .keyDown, event.isARepeat { return }
        defer { announce() }
        guard let bpm = tapper.tap(at: Self.time(of: event)) else { return }
        heard = songTempo.reading(tapped: bpm, atSpeed: model.speed)
        switch heard {
        case .matchesTempo: choice = nil
        case .matches(let correction): choice = correction
        case .differs(let bpm), .near(_, let bpm): choice = .tapped(bpm: bpm)
        case .tooFast, .tooSlow, nil: break
        }
    }

    /// Says how the tapping is going after each tap, for someone who can't
    /// see the hint change.
    private func announce() {
        AccessibilityNotification.Announcement(tapHint).post()
    }

    /// When a tap was made: the press or click's own time, so a busy moment
    /// before the tap is handled doesn't move the beat; now, for any other
    /// way of pressing Tap Tempo.
    private static func time(of event: NSEvent?) -> TimeInterval {
        guard let event, [.keyDown, .leftMouseDown, .leftMouseUp].contains(event.type) else {
            return ProcessInfo.processInfo.systemUptime
        }
        return event.timestamp
    }

    /// What Return does: use the tempo chosen, or confirm the one found.
    private var useTitle: String {
        if let bpm = choice.flatMap(songTempo.tempo(of:)) {
            return "Use \(Self.shown(bpm))"
        }
        guard hasTempo else { return "Use Tempo" }
        return model.isTempoEstimated ? "Sounds Right" : "Done"
    }

    /// Whether Return does anything: a tempo to use, or one to keep.
    private var canUse: Bool {
        choice == nil ? hasTempo : canCorrect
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
    private static func shown(_ bpm: Int) -> String { "\(bpm) BPM" }
}

#Preview("A tempo found on import") {
    TempoSheet(model: .preview()).environment(TempoCorrector.preview)
}

#Preview("Half chosen") {
    TempoSheet(model: .preview(), choice: .halve).environment(TempoCorrector.preview)
}

#Preview("Half chosen, with runs to move") {
    TempoSheet(model: .preview(), choice: .halve)
        .environment(TempoCorrector(journal: PreviewLibrary.practiced().journal))
}

#Preview("Tapped along, matching nothing listed") {
    TempoSheet(model: .preview(), choice: .tapped(bpm: 104)).environment(TempoCorrector.preview)
}

#Preview("Typed from a tab") {
    TempoSheet(model: .preview(), choice: .typed(bpm: 88)).environment(TempoCorrector.preview)
}

#Preview("A tempo confirmed") {
    TempoSheet(model: .preview(PreviewLibrary.confirmedTempoSong))
        .environment(TempoCorrector.preview)
}

#Preview("No tempo found") {
    TempoSheet(model: .preview(PreviewLibrary.noTempoSong)).environment(TempoCorrector.preview)
}

#Preview("The journal not open") {
    TempoSheet(model: .preview()).environment(TempoCorrector(journal: nil))
}

#Preview("Tapping along a slowed song") {
    TempoSheet(model: .slowed()).environment(TempoCorrector.preview)
}

extension PlayerModel {
    /// A preview's song, playing at 75%.
    fileprivate static func slowed() -> PlayerModel {
        let model = PlayerModel.preview()
        model.speed = 0.75
        return model
    }
}

extension TempoCorrector {
    /// A corrector for previews, on a journal kept in memory.
    fileprivate static var preview: TempoCorrector {
        TempoCorrector(journal: PreviewLibrary.empty().journal)
    }
}

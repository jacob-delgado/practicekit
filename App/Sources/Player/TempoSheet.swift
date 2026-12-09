import AppKit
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
    @Environment(\.openSettings) private var openSettings
    @AppStorage(AppSettings.settingsPane) private var settingsPane = SettingsView.Pane.general
    /// The correction chosen; nil keeps the tempo there is.
    @State private var choice: TempoCorrection?
    /// What the taps so far came to; nil before there were enough.
    @State private var heard: TapMatch?
    @State private var tapper = TapTempo(minimumTaps: TempoSheet.tapsNeeded)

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
    }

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
                .keyboardShortcut(.cancelAction)
            Button(action: use) { Text(useTitle).frame(minWidth: 96) }
                .keyboardShortcut(.defaultAction)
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
            .keyboardShortcut(.space, modifiers: [])
            Button("Tap Tempo", systemImage: "hand.tap", action: tap)
                .keyboardShortcut("t", modifiers: [])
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

    /// Whether a tempo can be chosen: the journal is open to move the runs.
    private var canCorrect: Bool { corrector?.canCorrect == true }

    /// The tempo there is, each correction it can take and a tempo tapped
    /// that matches none of them, slowest first.
    private var choices: [TempoCorrection?] {
        let tempo = model.song.info.fullSpeedBPM
        var listed: [TempoCorrection?] = hasTempo ? [nil] : []
        listed += TempoCorrection.offered(for: tempo)
        if case .differs(let bpm) = heard { listed.append(.tapped(bpm: bpm)) }
        return listed.sorted {
            ($0?.corrected(tempo) ?? tempo ?? 0) < ($1?.corrected(tempo) ?? tempo ?? 0)
        }
    }

    /// "46 BPM, half: a slower count", "92 BPM, as found".
    private func label(_ choice: TempoCorrection?) -> String {
        let tempo = model.song.info.fullSpeedBPM
        guard let choice else {
            return "\(tempo.map(Self.shown) ?? "No tempo"), "
                + (model.isTempoEstimated ? "as found" : "as it is")
        }
        let bpm = choice.corrected(tempo).map(Self.shown) ?? ""
        return switch choice {
        case .halve: "\(bpm), half: a slower count"
        case .double: "\(bpm), double: a faster count"
        case .third: "\(bpm), a third: for a slow blues or 6/8 found in eighths"
        case .triple: "\(bpm), three times: for a fast waltz found once a bar"
        case .tapped: "\(bpm), tapped"
        }
    }

    private var explanation: String {
        guard hasTempo else {
            return "No tempo was found in this song. Play it and press T each time your foot "
                + "lands: Progress measures your runs against the tempo you tap."
        }
        guard model.isTempoEstimated else {
            return "The beat you'd tap your foot to. If it isn't, choose another or tap along."
        }
        return "Found by listening, so it can be twice or half the beat you'd tap your foot "
            + "to. Not sure? Play the song and press T each time your foot lands."
    }

    /// What a correction does to the runs, in the slider's terms.
    private var moveNote: String? {
        guard choice != nil, canCorrect else { return nil }
        return "All runs and tempo goals on this song change to match: a run at 75% of full "
            + "speed stays at 75%."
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
        case .outOfRange(let bpm):
            let fast = bpm > TempoCorrection.songTempos.upperBound
            return "\(fast ? "Too fast" : "Too slow") for a song's beat: tap once a beat, "
                + "as your foot would."
        case .matches(.none):
            return "Your taps match \(label(nil))."
        case .matches(.some(let correction)):
            let faster = [.double, .triple].contains(correction)
            return "Your taps match \(label(correction))."
                + (faster ? " Sure that's your foot, not the strums?" : "")
        case .differs(let bpm):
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
        heard = TapMatch(heard: bpm, atSpeed: model.speed, tempo: model.song.info.fullSpeedBPM)
        switch heard {
        case .matches(let correction): choice = correction
        case .differs(let bpm): choice = .tapped(bpm: bpm)
        case .outOfRange, nil: break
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
        if let bpm = choice?.corrected(model.song.info.fullSpeedBPM) {
            return "Use \(Self.shown(bpm))"
        }
        guard hasTempo else { return "Use Tapped Tempo" }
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

/// What a tempo tapped came to against the song's: the tempo there is or
/// one of its corrections, when it's close to one, so a rough tap doesn't
/// replace a good tempo; another tempo; or no song's beat at all.
private enum TapMatch: Equatable {
    case matches(TempoCorrection?)
    case differs(bpm: Int)
    case outOfRange(bpm: Double)

    /// How far apart a tap and a tempo can be and still match.
    static let closeEnough = 0.08

    init(heard: Double, atSpeed speed: Double, tempo: Int?) {
        guard case .tapped(let bpm) = TempoCorrection.tapped(heard, atSpeed: speed) else {
            self = .outOfRange(bpm: heard / speed)
            return
        }
        let listed: [TempoCorrection?] = [nil] + TempoCorrection.offered(for: tempo)
        let match = listed.first { candidate in
            guard let target = candidate?.corrected(tempo) ?? tempo else { return false }
            return abs(Double(bpm - target)) / Double(target) <= Self.closeEnough
        }
        self = match.map { .matches($0) } ?? .differs(bpm: bpm)
    }
}

#Preview("A tempo found on import") {
    TempoSheet(model: .preview()).environment(TempoCorrector.preview)
}

#Preview("Half chosen") {
    TempoSheet(model: .preview(), choice: .halve).environment(TempoCorrector.preview)
}

#Preview("Tapped along, matching nothing listed") {
    TempoSheet(model: .preview(), choice: .tapped(bpm: 104)).environment(TempoCorrector.preview)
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

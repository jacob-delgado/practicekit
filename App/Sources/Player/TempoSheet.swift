import AppKit
import Journal
import Library
import Metronome
import SongTempo
import SwiftUI

/// Song Tempo: the song's full speed, kept as it is, corrected to the
/// tempo found or a share of it, tapped along as the song plays, or typed
/// as a tab prints it (docs/design.md, *Songs*). While it is open the
/// click plays the tempo chosen, so it can be heard against the song.
/// Return uses what is chosen.
struct TempoSheet: View {
    @Bindable var model: PlayerModel
    /// Where Undo Change Song Tempo goes: the player's window's.
    let undoManager: UndoManager?
    @Environment(TempoCorrector.self) private var corrector: TempoCorrector?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @AppStorage(AppSettings.settingsPane, store: AppSettings.store)
    private var settingsPane = SettingsView.Pane.general
    /// The correction chosen; nil keeps the tempo there is.
    @State private var choice: TempoCorrection?
    /// A tempo of the person's own, tapped or typed, that nothing listed
    /// gives; nil before there is one.
    @State private var own: TempoCorrection?
    /// What the taps so far came to; nil before there were enough.
    @State private var heard: TapReading?
    /// What a correction moves, once read; nil while it can't be.
    @State private var moves: TempoCorrector.Moves?
    @State private var tapper = TapTempo(minimumTaps: TempoSheet.tapsNeeded, window: .steadying)
    /// The tempo being typed; nil while it isn't.
    @State private var typing: Typing?
    /// A tempo typed that no song has, said until another is chosen.
    @State private var refused: Refused?
    /// Whether the tempo chosen is being used, so a second Return in the
    /// same moment doesn't save it twice.
    @State private var isUsing = false
    /// Opens the tempo field: digits pressed, or the empty own row chosen;
    /// nil once the field has the keyboard, or is closed.
    @State private var fieldOpening: TempoField.Opening?
    /// The click's volume before the sheet opened, to put back.
    @State private var clickBefore: Float?
    /// What a preview has done before it opens; nil in the app.
    private let before: Before?

    /// The taps a tempo is taken from: a few steady beats.
    nonisolated static let tapsNeeded = 4
    /// The taps after which a tempo has settled enough to stop.
    nonisolated static let tapsSteady = 8

    /// The sheet for `model`'s song, its changes undone by `undoManager`.
    /// A preview opens it with `choice` chosen, after `before`, and with
    /// `moves` read.
    init(
        model: PlayerModel, undoManager: UndoManager? = nil, choice: TempoCorrection? = nil,
        before: Before? = nil, moves: TempoCorrector.Moves? = nil
    ) {
        self.model = model
        self.undoManager = undoManager
        self.before = before
        _choice = State(initialValue: choice)
        _moves = State(initialValue: moves)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Song Tempo").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(Self.intro).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, Self.formInset)
            form
            VStack(alignment: .leading, spacing: 12) {
                if canCorrect { noteArea }
                buttons
            }
            .padding(.horizontal, Self.formInset)
        }
        .padding(20)
        .frame(width: 520)
        // As tall as it asks, not the height a sheet offers by default,
        // which comes from its window: a screen too short for it scrolls
        // its tempos (form).
        .presentationSizing(.fitted)
        .background { digitKeys }
        // Done alone: Escape closes the sheet too.
        .onExitCommand(perform: canCancel ? nil : { dismiss() })
        .onAppear(perform: appear)
        .onDisappear(perform: disappear)
        .onChange(of: model.hasBeats) { clickOn() }
        .onChange(of: chosenTempo, initial: true) { model.tempoTried = chosenTempo }
    }

    /// How far a grouped form sets its boxes in: the title and buttons
    /// line up with their edges.
    static let formInset: CGFloat = 20

    private static let intro =
        "The song's tempo at full speed: how many times a minute your foot taps. The click "
        + "follows it when it can, and Progress measures your runs against it. It doesn't "
        + "change how fast the song plays: Speed does that."

    /// The form at its full height while the screen has room for it; on
    /// one too short (1024 by 768, or a small Mac at Larger Text) the
    /// tempos scroll instead, so the buttons stay on the screen. A form
    /// that scrolls asks for less than its rows' height, so it can't size
    /// the sheet.
    private var form: some View {
        ViewThatFits(in: .vertical) {
            rows.scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            rows
        }
    }

    private var rows: some View {
        Form {
            Section {
                if !canCorrect { journalNotOpen }
                if !listed.isEmpty { picker }
                typeRow
            } header: {
                Text(listed.isEmpty ? "Type or tap the tempo" : "Choose the beat")
            } footer: {
                // Four lines kept, so the buttons stay put when a tab's
                // tempo typed brings its note.
                ZStack(alignment: .topLeading) {
                    Text("\n\n\n").hidden().accessibilityHidden(true)
                    Text(words.footer).foregroundStyle(.primary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            Section("Tap along") {
                tapRow
                // Two lines kept, so nothing moves as the hint grows.
                Text(tapHint).lineLimit(2, reservesSpace: true)
                if let clickLine = words.clickLine(isOn: model.clickVolume > 0) {
                    ZStack(alignment: .topLeading) {
                        Text("\n").hidden().accessibilityHidden(true)
                        Text(clickLine)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if let speedNote = words.speedNote { Text(speedNote) }
            }
        }
        .formStyle(.grouped)
    }

    /// The tempos listed, then the person's own, always last, so no row
    /// appears above another while it is clicked.
    private var picker: some View {
        Picker("Tempo", selection: row) {
            ForEach(listed, id: \.self) { listed in
                Text(words.label(listed)).tag(Row.listed(listed))
            }
            Text(words.ownLabel).tag(Row.own)
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
        .disabled(!canCorrect)
    }

    /// The tempo chosen, a BPM slower or faster, or typed as a tab or a
    /// chart prints it. With no tempo yet, only typed.
    private var typeRow: some View {
        HStack {
            Text("Tempo chosen:")
            Spacer()
            PlusMinus(
                names: .init(fewer: "Lower Tempo", more: "Raise Tempo"), value: steppedBPM,
                range: chosenTempo == nil ? Self.noTempo : TempoCorrection.songTempos
            ) {
                TempoField(
                    optional: typedBPM, range: TempoCorrection.songTempos, look: .field,
                    name: "Tempo chosen", opening: fieldOpening, onEdit: edited)
            }
            .fixedSize()
        }
        .disabled(!canCorrect)
    }

    /// Why the tempo can't change, with the way to open the journal.
    private var journalNotOpen: some View {
        VStack(alignment: .leading, spacing: 8) {
            TintedIconLabel(
                title: "Your practice journal couldn't open, so "
                    + (hasTempo
                        ? "you can confirm this tempo but not change it."
                        : "a tempo can't be set yet.")
                    + " Choosing your library folder again usually fixes it.",
                systemImage: "exclamationmark.triangle.fill", tint: .yellow)
            Button("Choose Library Folder…") {
                dismiss()
                settingsPane = .library
                openSettings()
            }
        }
    }

    /// Three lines kept for what a choice does, so the buttons stay put.
    private var noteArea: some View {
        ZStack(alignment: .topLeading) {
            Text("\n\n").hidden().accessibilityHidden(true)
            if let note = words.note(refused: refused.map(\.bpm), moves: moves) { Text(note) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var buttons: some View {
        HStack {
            Spacer()
            if canCancel {
                Button(hasTempo ? "Cancel" : "Not Now") { dismiss() }
                    .keyboardShortcut(typing == nil ? .cancelAction : nil)
            }
            Button(action: use) { Text(useTitle).frame(minWidth: 96) }
                .keyboardShortcut(.defaultAction)
                .disabled(!canUse)
        }
    }

    /// Play and Tap Tempo, by Space and T, so the hands stay on the
    /// guitar, and the click playing the tempo chosen.
    private var tapRow: some View {
        HStack(spacing: 12) {
            Button(
                model.isPlaying ? "Pause" : "Play",
                systemImage: model.isPlaying ? "pause.fill" : "play.fill"
            ) { model.togglePlay() }
            .keyboardShortcut(typing == nil ? KeyboardShortcut(.space, modifiers: []) : nil)
            Button("Tap Tempo", systemImage: "hand.tap", action: tap)
                .keyboardShortcut(typing == nil ? KeyboardShortcut("t", modifiers: []) : nil)
            if model.hasBeats {
                Spacer()
                Toggle("Click", isOn: clickIsOn)
                    .toggleStyle(.checkbox)
                    .help("Hear the tempo chosen as a click on the beats found")
            }
        }
        .onChange(of: model.speed) {
            tapper = TapTempo(minimumTaps: Self.tapsNeeded, window: .steadying)
            heard = nil
        }
    }
}

extension TempoSheet {
    /// What a preview does before it opens, the way a person does it.
    enum Before {
        /// Tapped along to `bpm` at the speed playing, then chose the
        /// tempo of the taps' own if `choosesOwn`.
        case tapped(Double, choosesOwn: Bool)
        /// Typed `bpm`, as a tab prints it.
        case typed(Int)
    }

    /// A row of the tempos to choose between.
    private enum Row: Hashable {
        /// The tempo there is (nil) or a correction offered.
        case listed(TempoCorrection?)
        /// The person's own tempo.
        case own
    }

    /// The tempo field while it is typed in: what was chosen before, to
    /// put back on Escape, and whether what's typed is a song's tempo.
    private struct Typing {
        let choice: TempoCorrection?
        let own: TempoCorrection?
        var isATempo = true
        /// Whether the field has the keyboard: until it has, a digit
        /// pressed is typed into it from here.
        var isFocused = false
    }

    /// A tempo typed that no song has; nil when it wasn't a number.
    private struct Refused {
        let bpm: Double?
    }

    private var hasTempo: Bool { model.song.info.tempoBPM != nil }

    /// The song's tempo and the one found, which corrections are of.
    private var songTempo: CorrectableTempo { model.song.info.tempo }

    /// Whether a tempo can be chosen: the journal is open to move the runs.
    private var canCorrect: Bool { corrector?.canCorrect == true }

    /// What the sheet says, as things stand.
    private var words: TempoWords {
        TempoWords(
            tempo: songTempo, isEstimated: model.isTempoEstimated, hasBeats: model.hasBeats,
            foundBeatsBPM: model.foundBeatsBPM,
            canCorrect: canCorrect, choice: choice, own: own, speed: model.speed)
    }

    private var tapHint: String { words.tapHint(taps: tapper.tapCount, heard: heard) }

    /// The tempo chosen, in whole BPM; nil with none found and none chosen.
    private var chosenTempo: Int? {
        choice.flatMap(songTempo.tempo(of:)) ?? songTempo.fullSpeed
    }

    /// The tempo there is and each correction it can take, slowest first.
    private var listed: [TempoCorrection?] {
        let listed: [TempoCorrection?] = (hasTempo ? [nil] : []) + songTempo.offered
        return listed.sorted { tempo(of: $0) < tempo(of: $1) }
    }

    private func tempo(of listed: TempoCorrection?) -> Int {
        (listed.flatMap(songTempo.tempo(of:)) ?? songTempo.fullSpeed) ?? 0
    }

    /// Which row is chosen; the person's own only once there is one.
    private var row: Binding<Row> {
        Binding {
            if let own, choice == own { .own } else { .listed(choice) }
        } set: { row in
            switch row {
            case .listed(let listed): choice = listed
            case .own:
                // Empty, it says to type a tempo: the field opens for it.
                if let own { choice = own } else { fieldOpening = .init(typed: nil) }
            }
            refused = nil
        }
    }

    /// The tempo between − and +, stepped a BPM at a time.
    private var steppedBPM: Binding<Double> {
        Binding {
            Double(chosenTempo ?? Self.unknownTempo)
        } set: { bpm in
            choose(typing: Int(bpm.rounded()))
        }
    }

    /// The tempo the field shows and sets; nil before there is one.
    private var typedBPM: Binding<Double?> {
        Binding {
            chosenTempo.map(Double.init)
        } set: { bpm in
            if let bpm { choose(typing: Int(bpm.rounded())) }
        }
    }

    /// Where − and + sit with no tempo yet: both off, as there is nothing
    /// to step from.
    private static let noTempo = Double(unknownTempo)...Double(unknownTempo)
    private static let unknownTempo = 100

    /// Chooses what typing `bpm` gives: the tempo there is, one listed, or
    /// a tempo of one's own.
    private func choose(typing bpm: Int) {
        let chosen = songTempo.choice(typing: bpm)
        if case .typed = chosen { own = chosen }
        choice = chosen
        refused = nil
    }

    /// Follows the tempo field: what's typed is chosen as it's typed, so
    /// Return uses it; Escape puts back what was chosen before.
    private func edited(_ edit: TempoField.Edit) {
        switch edit {
        case .began:
            typing = Typing(choice: choice, own: own)
        case .focused:
            typing?.isFocused = true
            fieldOpening = nil
        case .typed(let bpm):
            refused = nil
            guard let bpm, TempoCorrection.songTempos.contains(bpm.rounded()) else {
                typing?.isATempo = false
                return
            }
            typing?.isATempo = true
            choose(typing: Int(bpm.rounded()))
        case .refused(let bpm):
            refused = Refused(bpm: bpm)
        case .ended:
            typing = nil
            fieldOpening = nil
        case .submitted:
            typing = nil
            fieldOpening = nil
            use()
        case .cancelled:
            if let typing {
                choice = typing.choice
                own = typing.own
            }
            typing = nil
            fieldOpening = nil
            refused = nil
        }
    }

    /// The click on or off; on while the sheet is open, so the tempo
    /// chosen is heard.
    private var clickIsOn: Binding<Bool> {
        Binding {
            model.clickVolume > 0
        } set: {
            model.clickVolume = $0 ? Click.songLevel : 0
        }
    }

    /// Turns the click on, to hear the tempo chosen against the song, and
    /// reads what a correction would move.
    private func appear() {
        readMoves()
        clickOn()
        switch before {
        case .tapped(let bpm, let choosesOwn):
            hear(bpm)
            if choosesOwn, let own { choice = own }
        case .typed(let bpm): choose(typing: bpm)
        case nil: break
        }
    }

    /// The click on, to hear the tempo chosen, once the song's beats are
    /// found: as the sheet opens, or as they're found after.
    private func clickOn() {
        guard model.hasBeats, clickBefore == nil else { return }
        clickBefore = model.clickVolume
        if model.clickVolume == 0 { model.clickVolume = Click.songLevel }
    }

    /// The click goes back to the song's tempo, and to how it was before.
    private func disappear() {
        model.tempoTried = nil
        if let clickBefore, model.clickVolume != clickBefore { model.clickVolume = clickBefore }
    }

    /// Reads what a correction moves. One that can't be read leaves the
    /// note saying it without numbers: the correction still works, and
    /// saying why would only get in the way.
    private func readMoves() {
        guard moves == nil else { return }
        do {
            moves = try corrector?.moves(ofSong: model.song)
        } catch {
            moves = nil
        }
    }

    private func tap() {
        let event = NSApp.currentEvent
        // A held key repeats far faster than anyone taps: only a press counts.
        if let event, event.type == .keyDown, event.isARepeat { return }
        defer { announce() }
        guard let bpm = tapper.tap(at: Self.time(of: event)) else { return }
        hear(bpm)
    }

    /// Takes what the taps came to, `bpm` at the speed playing: a tempo
    /// listed is chosen, and one of the person's own is offered.
    private func hear(_ bpm: Double) {
        heard = songTempo.reading(tapped: bpm, atSpeed: model.speed)
        guard canCorrect else { return }
        switch heard {
        case .matchesTempo: choice = nil
        case .matches(let correction): choice = correction
        case .differs(let bpm), .near(_, let bpm):
            let ownWasChosen = own != nil && choice == own
            own = .tapped(bpm: bpm)
            // Taps rush: with a tempo listed, Return shouldn't take a
            // tempo of the taps' own until it's chosen.
            if !hasTempo || ownWasChosen { choice = own }
        case .tooFast, .tooSlow, nil: break
        }
        refused = nil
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
            return "Use \(TempoWords.shown(bpm))"
        }
        guard let fullSpeed = songTempo.fullSpeed else { return "Use Tempo" }
        // A tempo of the person's own beside it, not chosen: Return keeps
        // the one there is, so the button says so.
        if own != nil { return "Keep \(TempoWords.shown(fullSpeed))" }
        return model.isTempoEstimated ? "Sounds Right" : "Done"
    }

    /// Whether there is anything to cancel: not with a confirmed tempo and
    /// nothing else chosen, where Done alone closes the sheet.
    private var canCancel: Bool {
        !(hasTempo && !model.isTempoEstimated && choice == nil)
    }

    /// The digits, while no field is open: one opens the tempo field with
    /// it typed, so a tab's tempo is typed straight off the keyboard.
    private var digitKeys: some View {
        ForEach(0..<10, id: \.self) { digit in
            // Every digit pressed so far, so none is lost when two come
            // before the field shows the first.
            Button("Type \(digit)") {
                fieldOpening = .init(typed: (fieldOpening?.typed ?? "") + "\(digit)")
            }
            .keyboardShortcut(
                typing?.isFocused != true && canCorrect
                    ? KeyboardShortcut(KeyEquivalent(Character("\(digit)")), modifiers: [])
                    : nil)
        }
        .hidden()
        .accessibilityHidden(true)
    }

    /// Whether Return does anything: a tempo to use, or one to keep, and
    /// not while what's typed is no tempo.
    private var canUse: Bool {
        guard typing?.isATempo != false else { return false }
        return choice == nil ? hasTempo : canCorrect
    }

    private func use() {
        guard canUse, !isUsing else { return }
        isUsing = true
        if let corrector, let choice {
            model.correctTempo(choice, savingWith: corrector, undoingWith: undoManager)
        } else if let corrector, model.isTempoEstimated {
            model.confirmTempo(savingWith: corrector, undoingWith: undoManager)
        }
        dismiss()
    }

}

#Preview("A tempo found on import") {
    TempoSheet(model: .preview()).environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Beats found: the click plays the tempo chosen") {
    TempoSheet(model: .withBeats()).environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Beats found: a tempo of your own the click can't play") {
    TempoSheet(model: .withBeats(), before: .tapped(120, choosesOwn: true))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Beats found: a tab's tempo near the beats, with runs to move") {
    TempoSheet(
        model: .withBeats(), before: .typed(88), moves: .init(bestClean: 70, moved: 12)
    )
    .environment(TempoCorrector.preview)
    .sizedAsPresented()
}

#Preview("Half chosen, with runs to move") {
    TempoSheet(model: .preview(), choice: .halve, moves: .init(bestClean: 90, moved: 38))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Tapped along, matching nothing listed") {
    TempoSheet(model: .preview(), before: .tapped(120, choosesOwn: false))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Tapped close to the estimate") {
    TempoSheet(model: .preview(), before: .tapped(104, choosesOwn: false))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Typed from a tab, near the estimate") {
    TempoSheet(model: .preview(), before: .typed(88)).environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("Corrected to half: the estimate offered back") {
    TempoSheet(model: .preview(PreviewLibrary.halvedTempoSong))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("A tempo confirmed") {
    TempoSheet(model: .preview(PreviewLibrary.confirmedTempoSong))
        .environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("No tempo found") {
    TempoSheet(model: .preview(PreviewLibrary.noTempoSong)).environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("The journal not open") {
    TempoSheet(model: .preview()).environment(TempoCorrector(journal: nil))
        .sizedAsPresented()
}

#Preview("Tapping along a slowed song") {
    TempoSheet(model: .slowed()).environment(TempoCorrector.preview)
        .sizedAsPresented()
}

#Preview("On a screen too short for it: the tempos scroll") {
    // As on a 1024 by 768 screen, or a small one at Larger Text.
    TempoSheet(model: .withBeats()).environment(TempoCorrector.preview)
        .frame(height: 560)
}

extension View {
    /// A preview of the sheet at the height it takes on a screen with
    /// room: a preview offers less, which scrolls its tempos.
    fileprivate func sizedAsPresented() -> some View {
        fixedSize(horizontal: false, vertical: true)
    }
}

extension PlayerModel {
    /// A preview's song, playing at 75%.
    fileprivate static func slowed() -> PlayerModel {
        let model = PlayerModel.preview()
        model.speed = 0.75
        return model
    }

    /// A preview's song whose beats were found, so it has a click.
    fileprivate static func withBeats() -> PlayerModel {
        let model = PlayerModel.preview()
        model.hasBeats = true
        model.foundBeatsBPM = 92
        return model
    }
}

extension TempoCorrector {
    /// A corrector for previews, on a journal kept in memory.
    fileprivate static var preview: TempoCorrector {
        TempoCorrector(journal: PreviewLibrary.empty().journal)
    }
}

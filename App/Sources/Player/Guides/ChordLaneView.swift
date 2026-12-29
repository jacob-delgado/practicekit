import Library
import PracticeVocabulary
import SwiftUI
import Theory

/// The song's chords in time above the waveform (View › Show Chords),
/// scrolling with the song. Find Chords makes a first draft from the sound;
/// the person corrects it: rename or remove a chord from its menu, or add
/// one at the play position as the change happens (⌃⌘K).
struct ChordLaneView: View {
    let model: PlayerModel
    @State private var naming: ChordNaming?
    @State private var isConfirmingDraft = false

    private var lane: ChordLane { model.chordLane }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            actions
            if lane.hasChords, let timeline = lane.timeline {
                ChordBlocks(model: model, timeline: timeline, naming: $naming)
            } else {
                // Shown while a draft is found too, so the waveform below
                // doesn't move up, then down; then it says only that, as a
                // chord added meanwhile would make the draft be refused.
                Text(
                    lane.isFinding
                        ? "No chords yet: a first draft is being found from the sound."
                        : "No chords yet: find a first draft from the sound, or add them as the song plays."
                )
            }
            easierCapo
            if let problem = lane.problem {
                TintedIconLabel.problem(problem)
                    .font(.callout)
            }
        }
        .sheet(item: $naming) { naming in
            ChordNameSheet(
                naming: naming, initial: initialSymbol(naming), shapes: shapesNote,
                save: { save($0, naming) })
        }
        .confirmationDialog(replacing.question, isPresented: $isConfirmingDraft) {
            Button(replacing.answer, role: .destructive) {
                Task { await model.findChordsReplacingChanges() }
            }
        } message: {
            Text(replacing.message)
        }
    }

    /// The chord now and next, and how they're named.
    private var header: some View {
        HStack {
            Text("Chords").font(.headline)
            ChordsNow(model: model)
            if let shapes = model.shapesCaption {
                Text(shapes)
                    .help("Each chord is named by the shape to play on your guitar as set up")
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
    }

    /// The capo that makes the song's chords easier than the person's
    /// does, when there are chords and the Key control doesn't offer it
    /// already, in Tuning and Capo's words (``PlayerModel/easiestCapoSaid``):
    /// "Easiest with capo 3: G shapes.", "Easier with capo 2: G shapes.",
    /// and after it, where the person's capo is the band's, what the move
    /// leaves.
    @ViewBuilder private var easierCapo: some View {
        if lane.hasChords, let easier = model.easierCapo, let said = model.easiestCapoSaid,
            !model.offersBesideKey(capo: easier.fret)
        {
            HStack {
                Text(said)
                Button(PlayerModel.capoAction(easier.fret)) { model.yourCapo = easier.fret }
            }
            .font(.callout)
        }
    }

    /// Behind a capo or on a guitar tuned down, what to type: the shape
    /// played, and what one sounds as here. Nil when shapes sound as named.
    private var shapesNote: String? {
        guard let caption = model.shapesCaption,
            let shape = Chord(symbol: "G").map({ model.shapesKey.recorded($0) })
        else { return nil }
        return
            "\(caption): type the shape you play. A G shape here sounds as \(model.heardKey.name(of: shape))."
    }

    /// A row of its own: beside the chord now and next, four buttons
    /// crowd a narrow player until its words wrap and its last is cut.
    private var actions: some View {
        HStack {
            Button("Add Chord Here…") { naming = .add(at: model.positionSeconds) }
                .keyboardShortcut("k", modifiers: [.command, .control])
                .help("Starts a chord at the play position: press it as the change happens")
            // The chord now's Rename and Remove, outside its context
            // menu, which a novice doesn't think to open; paused only, as
            // playing they'd act on whichever chord had come by then.
            if !model.isPlaying, let index = nowIndex {
                Button("Rename \(shapeName(at: index))…") { naming = .rename(index) }
                    .help("Rename the chord at the play position")
                Button("Remove \(shapeName(at: index))") {
                    lane.remove(index)
                }
                .help("Remove the chord at the play position (Edit › Undo puts it back)")
            }
            Spacer()
            if lane.isFinding {
                FindingChords()
            } else {
                Button(findTitle, action: findDraft)
                    .help("A first draft from the guitar and bass, to correct by ear")
            }
        }
    }

    /// Find Chords, by where the chords came from: "Again" once chords
    /// were found, and the ellipsis where it asks before replacing a
    /// person's. With none to show, as the lane says, plain.
    private var findTitle: String {
        guard lane.hasChords, let timeline = lane.timeline else { return "Find Chords" }
        return switch timeline.source {
        case .found: "Find Chords Again"
        case .corrected: "Find Chords Again…"
        case .added: "Find Chords…"
        }
    }

    /// What Find Chords asks before a draft replaces a person's chords,
    /// naming them as they came: added by hand, or found and corrected,
    /// and that Edit › Undo brings them back, kept on one line as the
    /// menu names it, while the song is open: Undo goes with it, and a
    /// draft found once it has closed is let go
    /// (`ChordLane.findDraftReplacingChanges`).
    private var replacing: ReplaceQuestion {
        lane.timeline?.source == .added ? .replacingAdded : .replacingCorrected
    }

    /// Saves a chord typed by its shape, as the recording names it.
    private func save(_ shape: Chord, _ naming: ChordNaming) {
        let chord = model.shapesKey.recorded(shape)
        switch naming {
        case .add(let time): lane.add(chord, at: time)
        case .rename(let index): lane.rename(index, to: chord)
        }
    }

    /// Which chord sounds at the play position.
    private var nowIndex: Int? { lane.timeline?.index(at: model.positionSeconds) }

    private func shapeName(at index: Int) -> String {
        lane.timeline.map { model.shapesKey.name(of: $0.changes[index].chord) } ?? ""
    }

    /// Finds a draft, reading the chords afresh first, as another window
    /// may have changed them since: asks before replacing a person's.
    private func findDraft() {
        guard lane.read() else { return }
        if lane.timeline?.isChangedByAPerson == true {
            isConfirmingDraft = true
        } else {
            Task { await model.findChords() }
        }
    }

    private func initialSymbol(_ naming: ChordNaming) -> String {
        guard case .rename(let index) = naming, let timeline = lane.timeline,
            timeline.changes.indices.contains(index)
        else { return "" }
        return model.shapesKey.name(of: timeline.changes[index].chord)
    }
}

/// What shows in Find Chords' place while a draft is found, which takes
/// seconds: a spinner named for what it waits on, on screen and for
/// VoiceOver.
private struct FindingChords: View {
    var body: some View {
        HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text("Finding chords…")
        }
        .accessibilityElement(children: .combine)
    }
}

/// What Find Chords asks before a draft replaces a person's chords: the
/// question, the button that answers it, and what it does.
private struct ReplaceQuestion {
    let question: String
    let answer: String
    let message: String
}

/// What the chord name sheet is for: a new chord at a time, or renaming one.
enum ChordNaming: Identifiable, Hashable {
    case add(at: Double)
    case rename(Int)

    var id: Self { self }
}

/// The chord now and the next, beside the lane's name: a view of its own,
/// as the play position it reads moves about thirty times a second, so
/// only these words are drawn again as it does, not the lane, its
/// actions and the chords in view.
private struct ChordsNow: View {
    let model: PlayerModel

    private var lane: ChordLane { model.chordLane }

    var body: some View {
        if let now {
            Text("Now: \(now)").monospacedDigit()
                .accessibilityLabel("Chord now")
                .accessibilityValue(now)
        }
        if let next {
            Text("Next: \(next)").monospacedDigit()
                .accessibilityLabel("Next chord")
                .accessibilityValue(next)
        }
    }

    /// The chord sounding at the play position, and what it sounds as when
    /// a capo or tuning names it by its shape: "G (sounds A)".
    private var now: String? {
        guard let timeline = lane.timeline, let index = timeline.index(at: model.positionSeconds)
        else { return nil }
        return model.bothNames(of: timeline.changes[index].chord)
    }

    /// The next chord, and the beats counted until it: "D in 3 beats".
    private var next: String? {
        guard let timeline = lane.timeline,
            let index = timeline.next(after: model.positionSeconds)
        else { return nil }
        let name = model.shapesKey.name(of: timeline.changes[index].chord)
        guard
            let beats = timeline.beatsUntilNextChange(at: model.positionSeconds, on: lane.beats)
        else { return name }
        return "\(name) in \(beats) \(beats == 1 ? "beat" : "beats")"
    }
}

/// The chords in view, each a block from its start to the next; the one
/// sounding stands out.
private struct ChordBlocks: View {
    let model: PlayerModel
    let timeline: ChordTimeline
    @Binding var naming: ChordNaming?

    var body: some View {
        let window = model.notesWindow
        let span = max(window.upperBound - window.lowerBound, 0.001)
        let sounding = timeline.index(at: model.positionSeconds)
        GeometryReader { geometry in
            ForEach(Array(timeline.changes.enumerated()), id: \.offset) { index, change in
                let end = timeline.end(of: index, songEnd: model.durationSeconds)
                if end > window.lowerBound, change.time < window.upperBound {
                    let start = max(change.time, window.lowerBound)
                    let x = CGFloat((start - window.lowerBound) / span) * geometry.size.width
                    let width =
                        CGFloat((min(end, window.upperBound) - start) / span)
                        * geometry.size.width
                    block(index, change, end: end, width: width, isSounding: index == sounding)
                        .offset(x: x)
                }
            }
        }
        .frame(height: 28)
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Chords")
    }

    private func block(
        _ index: Int, _ change: ChordTimeline.Change, end: Double, width: CGFloat,
        isSounding: Bool
    ) -> some View {
        let name = model.shapesKey.name(of: change.chord)
        let said =
            "\(model.bothNames(of: change.chord)), \(WaveformView.clock(change.time)) to \(WaveformView.clock(end))"
        return Button {
            model.seek(toSeconds: change.time)
        } label: {
            Text(name)
                .font(.callout.weight(isSounding ? .semibold : .regular))
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(width: max(width - 2, 2), height: 24, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.accentColor.opacity(isSounding ? 0.4 : 0.15)))
        }
        .buttonStyle(.plain)
        .help(said)
        .accessibilityLabel(said)
        // Named as the buttons over the lane name them.
        .contextMenu {
            Button("Rename \(name)…") { naming = .rename(index) }
            Button("Remove \(name)", role: .destructive) {
                model.chordLane.remove(index)
            }
        }
        .accessibilityAction(named: "Rename") { naming = .rename(index) }
        .accessibilityAction(named: "Remove") {
            model.chordLane.remove(index)
        }
    }
}

/// Asks for a chord's name: "G", "Am7", "F♯m", "Bb7".
struct ChordNameSheet: View {
    let naming: ChordNaming
    let initial: String
    /// Behind a capo or on a guitar tuned down, to type the shape played.
    var shapes: String?
    let save: (Chord) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var symbol = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).sheetTitleStyle()
            // No sample chord in the field: "Am7" there read as the answer.
            TextField("Chord", text: $symbol)
                .onSubmit(commit)
            Text(
                "Type the letter, then the kind: G, Am, D7, Cmaj7, Asus4. Add # or b for a sharp or flat: F#m, Bb. The kinds: the letter alone for major, m for minor, 7, m7, maj7, sus2, sus4, 5, dim, m7b5, 6 and add9."
            )
            .font(.callout)
            .fixedSize(horizontal: false, vertical: true)
            if let shapes {
                Text(shapes)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save", action: commit)
                    .keyboardShortcut(.defaultAction)
                    .disabled(chord == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { symbol = initial }
    }

    private var title: String {
        switch naming {
        case .add(let time): "Add a Chord at \(WaveformView.clock(time))"
        case .rename: "Rename Chord"
        }
    }

    private var chord: Chord? {
        Chord(symbol: symbol.trimmingCharacters(in: .whitespaces))
    }

    private func commit() {
        guard let chord else { return }
        save(chord)
        dismiss()
    }
}

#Preview("No chords yet") {
    ChordLaneView(model: .preview())
        .frame(width: 720)
        .padding()
}

#Preview("Chords corrected by ear") {
    let model = PlayerModel.preview().keepingChords(PlayerModel.previewChords)
    model.chordLane.beats = PlayerModel.previewBeats
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
        .showingProblems(of: model)
}

#Preview("Chords added by hand, never found") {
    let added = ChordTimeline(changes: PlayerModel.previewChords.changes, source: .added)
    let model = PlayerModel.preview().keepingChords(added)
    model.chordLane.beats = PlayerModel.previewBeats
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("A chord added, then undone") {
    let model = PlayerModel.preview().keepingChords(ChordTimeline(source: .added))
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

#if DEBUG
    #Preview("Finding a first draft") {
        let model = PlayerModel.preview()
        model.chordLane.previewFinding()
        return ChordLaneView(model: model)
            .frame(width: 720)
            .padding()
    }
#endif

#Preview("Chords in G behind your capo at 2, easier with none") {
    let model = PlayerModel.preview().keepingChords(PlayerModel.previewChords)
    model.chordLane.beats = PlayerModel.previewBeats
    model.likelyKey = ModalScale(home: PitchClass(7), mode: .ionian)
    model.yourCapo = 2
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Chords a capo makes easier") {
    let model = PlayerModel.preview().keepingChords(chordsInBFlat)
    model.chordLane.beats = PlayerModel.previewBeats
    model.likelyKey = ModalScale(home: PitchClass(10), mode: .ionian)
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("Chords in A behind the band's capo 7, easier at capo 2") {
    let model = PlayerModel.preview().keepingChords(chordsInA)
    model.chordLane.beats = PlayerModel.previewBeats
    model.likelyKey = ModalScale(home: PitchClass(9), mode: .ionian)
    model.songTuning.recordedCapo = 7
    model.yourCapo = 7
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

#Preview("No chords yet, in a key a capo makes easier") {
    let model = PlayerModel.preview()
    model.likelyKey = ModalScale(home: PitchClass(10), mode: .ionian)
    return ChordLaneView(model: model)
        .frame(width: 720)
        .padding()
}

/// The sample chords moved up to B♭ (B♭, F, Gm and E♭), whose easiest
/// shapes are G's behind capo 3.
@MainActor private var chordsInBFlat: ChordTimeline { previewChords(movedUp: 3) }

/// The sample chords moved up to A (A, E, F♯m and D), D's shapes behind
/// capo 7.
@MainActor private var chordsInA: ChordTimeline { previewChords(movedUp: 2) }

/// The sample chords (G, D, Em and C) moved up `semitones`.
@MainActor private func previewChords(movedUp semitones: Int) -> ChordTimeline {
    let up = KeyShift(semitones: semitones)
    return ChordTimeline(
        changes: PlayerModel.previewChords.changes.map {
            ChordTimeline.Change(time: $0.time, chord: $0.chord.transposed(by: up))
        },
        source: .corrected)
}

#Preview("Add a chord") {
    ChordNameSheet(naming: .add(at: 48), initial: "") { _ in }
}

#Preview("Rename a chord") {
    ChordNameSheet(naming: .rename(0), initial: "Am7") { _ in }
}

#Preview("Rename a chord behind your capo at 2") {
    ChordNameSheet(
        naming: .rename(0), initial: "G",
        shapes: "Shapes for capo 2: type the shape you play. A G shape here sounds as A."
    ) { _ in }
}

extension ReplaceQuestion {
    /// Before a draft replaces chords added by hand.
    fileprivate static let replacingAdded = ReplaceQuestion(
        question: "Replace the chords you added?", answer: "Replace Chords",
        message: "A first draft from the sound replaces the chords you added by hand. "
            + "While this song is open, Edit\u{00A0}›\u{00A0}Undo brings them back.")
    /// Before a draft replaces chords found and corrected.
    fileprivate static let replacingCorrected = ReplaceQuestion(
        question: "Replace your corrected chords?", answer: "Find Chords Again",
        message: "A new draft from the sound replaces the chords you've corrected. "
            + "While this song is open, Edit\u{00A0}›\u{00A0}Undo brings them back.")
}

#if DEBUG
    /// Find Chords' question, `asked` (``AlertWords``).
    @MainActor
    private func replaceWords(_ asked: ReplaceQuestion) -> some View {
        AlertWords(
            title: asked.question, message: asked.message, buttons: [asked.answer, "Cancel"],
            destructive: asked.answer, hasDefault: false)
    }

    #Preview("Find Chords, replacing chords added by hand") {
        replaceWords(.replacingAdded)
    }

    #Preview("Find Chords Again, replacing corrected chords") {
        replaceWords(.replacingCorrected)
    }
#endif

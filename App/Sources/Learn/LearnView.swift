import Journal
import Library
import Practice
import PracticeVocabulary
import SwiftUI
import Theory

/// Theory and cards: the circle of fifths and the chosen key beside it, the
/// key on the fretboard, a flash card, and the lessons, on one page.
struct LearnView: View {
    @Environment(ScaleListener.self) private var listener
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Bindable var model: LearnModel
    /// The library's songs, for a key's lists of them.
    var songs: [Song] = []
    /// Opens a song.
    var openSong: (Song) -> Void = { _ in }
    /// Sets Today's scale and opens Today.
    var practice: (Drill) -> Void = { _ in }
    /// Each song's likely key, read from the journal once per visit.
    @State private var songKeys: [Song.ID: ModalScale] = [:]

    /// The circle's size: larger for modes, whose names sit round it, than
    /// for keys, whose counts of sharps and flats do.
    private var circleSize: CGFloat { model.showing == .modes ? 360 : 320 }
    /// The narrowest the key's text gets beside the circle.
    private static let panelMinimumWidth: CGFloat = 220
    var body: some View {
        ScrollViewReader { scroller in
            ScrollView { page }
                // Show Lesson lands on the lesson's own text, under the
                // lessons, past the fold.
                .onChange(of: model.lessonsShown) {
                    withAnimation(reduceMotion ? nil : .default) {
                        scroller.scrollTo(Lessons.chosenID, anchor: .top)
                    }
                }
        }
        .navigationTitle("Theory and Cards")
        // The page's two views, switched where a Mac app switches views:
        // the toolbar, and the View menu.
        .toolbar {
            ToolbarItem(placement: .principal) {
                // Named apart from the neck's picker, as VoiceOver lists both.
                Picker(
                    "Keys or Modes",
                    selection: Binding(get: { model.showing }, set: { model.showView($0) })
                ) {
                    ForEach(LearnModel.Showing.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .help("Keys, or the modes each key holds")
            }
        }
        .focusedSceneValue(\.theory, model)
        .focusedSceneValue(\.scaleListener, listener)
        .task { model.refresh() }
        // A melody or a progression stops with the page.
        .onDisappear { model.stopSounds() }
        .task(id: SongKeysAsked(songs: songs.map(\.id), times: model.keysAskedFor)) {
            let keys = await model.likelyKeys(of: songs)
            // A newer list of songs has taken over.
            guard !Task.isCancelled else { return }
            songKeys = keys
        }
    }

    /// The page, the next lesson named at its top: the lessons sit under
    /// the circle, the card and the neck, past the fold of most windows.
    private var page: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Theory and Cards").pageTitleStyle()
            NextLesson(model: model)
            TheoryLayout(panelMinimumWidth: Self.panelMinimumWidth) {
                circle; panelColumn; card
            }
            // The picker beside the title, or under it when five views
            // don't fit beside it, or a column of choices when they
            // don't fit in a row at all.
            ViewThatFits(in: .horizontal) {
                HStack {
                    neckTitle.fixedSize()
                    Spacer()
                    neckPicker.pickerStyle(.segmented)
                }
                VStack(alignment: .leading, spacing: 8) {
                    neckTitle
                    neckPicker.pickerStyle(.segmented)
                }
                VStack(alignment: .leading, spacing: 8) {
                    neckTitle
                    neckPicker.pickerStyle(.radioGroup)
                }
            }
            if let place = model.cardPlace {
                cardBoard(place)
                Text(
                    model.isShowingAnswer
                        ? "Choose another deck to see all of \(model.pageName) on the neck."
                        : "Note names are hidden until you show the answer."
                )
            } else {
                board
                if let legend = model.neckLegend {
                    Text(legend).fixedSize(horizontal: false, vertical: true)
                }
            }
            Lessons(model: model)
        }
        .padding(24)
    }

    @ViewBuilder
    private var circle: some View {
        switch model.showing {
        case .keys:
            // Room under the circle for the counts outside it at the
            // bottom, two deep where a key is written both ways.
            VStack(spacing: 12) {
                // Hidden while a card asks what it shows, as the neck hides
                // its names.
                CircleOfFifths(
                    selected: model.key, ring: model.ring, play: { model.play(chord: $0) },
                    choose: { model.choose($0, on: $1) }
                )
                .opacity(model.circleAnswersTheCard ? 0 : 1)
                .accessibilityHidden(model.circleAnswersTheCard)
                .disabled(model.circleAnswersTheCard)
                .overlay {
                    if model.circleAnswersTheCard {
                        Text("The circle is hidden until you show the answer.")
                            .multilineTextAlignment(.center)
                            .frame(width: circleSize * 0.6)
                    }
                }
                .frame(width: circleSize, height: circleSize)
                // "1♯" read alone can pass for a degree, as "♯4" is one
                // on the Modes view's tiles.
                // Hidden with the circle, whose counts it points to.
                Text("Outside each key: its number of sharps or flats.")
                    .font(.callout)
                    .frame(width: circleSize)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(model.circleAnswersTheCard ? 0 : 1)
                    .accessibilityHidden(model.circleAnswersTheCard)
            }
        case .modes:
            VStack(spacing: 4) {
                ModeCircle(
                    modal: model.modal, chooseFamily: { model.choose($0) },
                    choose: { model.choose($0) }
                )
                .frame(width: circleSize, height: circleSize)
                Text(
                    "Around the arc the notes stay and home moves: one place clockwise is one mode darker. Along the row of modes home stays and one note moves: each step darker lowers one note, so it shares its notes with the key one step counterclockwise, which has one sharp fewer or one flat more."
                )
                .font(.callout)
                .frame(width: circleSize, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                // The rule worked on the home shown, so it can be checked
                // against the row beside it.
                let worked = ModeGuide.signaturesAlongTheRow(from: model.modal)
                Text(worked)
                    .font(.callout)
                    .frame(width: circleSize, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(Spelling.spoken(worked))
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch model.showing {
        case .keys:
            let keyed = songs.compactMap { song in songKeys[song.id].map { (song: song, key: $0) } }
            KeyDetail(
                model: model, songs: keyed.filter { $0.key.playsTheNotes(of: model.key) },
                homeSongs: keyed.filter { $0.key.sharesOnlyTheHome(of: model.modal) },
                openSong: openSong)
        case .modes:
            ModePanel(model: model, practice: practice)
        }
    }

    private var panelColumn: some View {
        panel.frame(minWidth: Self.panelMinimumWidth, maxWidth: .infinity, alignment: .leading)
    }

    private var card: some View {
        FlashCard(model: model).frame(width: 280)
    }

    private var neckTitle: some View {
        Text(
            model.cardPlace == nil
                ? "\(model.pageName) on the neck" : "The card's place on the neck"
        )
        .font(.title3.weight(.semibold))
        .accessibilityAddTraits(.isHeader)
    }

    private var neckPicker: some View {
        Picker("Neck shows", selection: $model.neckView) {
            ForEach(model.neckChart.views) { Text($0.rawValue).tag($0) }
        }
        .labelsHidden()
        .fixedSize()
        // The neck shows only a Fretboard card's place while one is up.
        .disabled(model.cardPlace != nil)
    }

    /// What the bright notes are, where the view fades the rest.
    private var litAre: String? {
        switch model.neckView {
        case .targets: "Bright: the chord's notes, to land on"
        case .fromPentatonic where model.modal.fromPentatonic != nil:
            "Bright: the pentatonic shape you know"
        default: nil
        }
    }

    /// A Fretboard card's place alone, so nothing else on the neck answers
    /// it: no other notes to count from, no home ring, and the strings
    /// named by number while it asks, its note a question mark until the
    /// answer shows.
    private func cardBoard(_ place: FretNote) -> some View {
        let answer: String? =
            if case .answer(let card) = model.deal.face { card.answer } else { nil }
        return FretboardView(
            notes: [place], frets: 0...12,
            summary: answer.map { "Fretboard: \($0), at the place the card asked about" }
                ?? "Fretboard: the place the card asks about, its note hidden",
            labels: ["\(place.string)-\(place.fret)": answer ?? "?"],
            stringNames: answer == nil ? .numbers : .letters,
            play: { model.play(note: $0) })
    }

    private var board: some View {
        let dots = model.boardDots
        let frets = model.neckChart.frets(model.neckView)
        let places = { (marks: Set<NeckChart.Mark>) in
            Set(dots.filter { marks.contains($0.mark) }.map { "\($0.note.string)-\($0.note.fret)" })
        }
        return FretboardView(
            notes: dots.filter { $0.mark != .rest }.map(\.note),
            faded: dots.filter { $0.mark == .rest }.map(\.note), frets: frets,
            summary:
                "Fretboard: the notes of \(model.pageName), frets 0 to \(frets.upperBound), showing \(model.neckView.rawValue.lowercased()); click a note to hear it",
            labels: Dictionary(
                uniqueKeysWithValues: dots.map { ("\($0.note.string)-\($0.note.fret)", $0.label) }),
            marked: places([.changed]), markedAre: model.neckChart.markedAre,
            squared: places([.added]),
            addedAre: model.neckChart.addedAre, showsKey: true,
            litAre: litAre,
            play: { model.play(note: $0) }
        )
        // The targets follow the backing chord: read it as the bars go by.
        .task(id: model.neckView == .targets && listener.sound.hasChords) {
            while model.neckView == .targets, listener.sound.hasChords, !Task.isCancelled {
                let now = listener.chordNow()
                if now != model.chordNow { model.chordNow = now }
                try? await Task.sleep(for: .milliseconds(100))
            }
            if model.chordNow != nil { model.chordNow = nil }
        }
    }
}

/// The page as the window's detail shows it, `width` by `height`, with
/// no one practicing and no sound.
@MainActor
private func learnPreview(
    _ model: LearnModel, width: CGFloat = 1100, height: CGFloat = 900
) -> some View {
    LearnView(model: model)
        .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
        .environment(MetronomeModel(offline: true))
        .frame(width: width, height: height)
}

/// G Mixolydian in the Modes view, the neck showing `neckView`: its notes
/// from the pentatonic unless said.
@MainActor
private func mixolydian(showing neckView: NeckChart.View = .fromPentatonic) -> LearnModel {
    let model = LearnModel.preview()
    // Opened already, so the page's first refresh keeps Modes rather than
    // turning to the next lesson's chapter.
    model.refresh()
    model.showView(.modes)
    model.choose(ModalScale(home: PitchClass(7), mode: .mixolydian))
    model.neckView = neckView
    return model
}

#Preview("Keys, a wide window") {
    learnPreview(.preview())
}

#Preview("Keys, a wide window, dark") {
    learnPreview(.preview())
        .preferredColorScheme(.dark)
}

#Preview("Keys, E minor chosen") {
    let model = LearnModel.preview()
    model.choose(Key(PitchClass(7)), on: .relativeMinor)
    return learnPreview(model)
}

#Preview("Keys, a Fretboard card asking") {
    let model = LearnModel.preview()
    model.deck = .fretboard
    return learnPreview(model)
}

#Preview("Keys, a card the circle answers: the circle and its caption hidden") {
    let model = LearnModel.preview()
    // Opened already, so the page's first refresh keeps the card dealt.
    model.refresh()
    model.deck = .fifthUp
    // No person, so no answer is saved: each turns to the next.
    while case .question = model.deal.face, !model.circleAnswersTheCard {
        model.showAnswer()
        model.answer(knewIt: true)
    }
    return learnPreview(model)
}

#Preview("Keys, a medium window: the card under the key") {
    learnPreview(.preview(), width: 760, height: 1100)
}

// The usual window's page, with scroll bars showing: too narrow for the
// card under the key's text, wide enough for the text beside the circle.
#Preview("Keys, the usual window: the card under both") {
    learnPreview(.preview(), width: 660, height: 1100)
}

// The smallest window (760) less the sidebar as it opens (240).
#Preview("Keys, the smallest window: all stacked") {
    learnPreview(.preview(), width: 520, height: 1500)
}

#Preview("Modes, from the pentatonic") {
    learnPreview(mixolydian(), height: 1300)
}

#Preview("Modes, from the pentatonic, dark") {
    learnPreview(mixolydian(), height: 1300)
        .preferredColorScheme(.dark)
}

#Preview("Modes, the smallest window") {
    learnPreview(mixolydian(), width: 520, height: 1900)
}

#Preview("Modes, the neck by degree") {
    learnPreview(mixolydian(showing: .degrees), height: 1300)
}

#Preview("Modes, the neck's home chord") {
    learnPreview(mixolydian(showing: .homeChord), height: 1300)
}

#Preview("Modes, the neck's targets") {
    learnPreview(mixolydian(showing: .targets), height: 1300)
}

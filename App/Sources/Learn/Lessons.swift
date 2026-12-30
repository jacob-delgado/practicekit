import AudioEngine
import Journal
import Practice
import SwiftUI
import Theory

/// The lessons, one path of Keys then Modes, each marked done, next or
/// neither, and the chosen lesson's text, with a sound to hear for some
/// of the modes' and a box to mark it done.
struct Lessons: View {
    @Bindable var model: LearnModel
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome
    /// The lesson's row Show Lesson opened, for the keyboard.
    @FocusState private var focusedRow: Int?
    /// The lesson's text, for VoiceOver, as Show Lesson opens it.
    @AccessibilityFocusState private var isTextFocused: Bool

    /// The chosen lesson's text, which Show Lesson scrolls to.
    static let chosenID = "chosen lesson"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lessons").font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            ForEach(TheoryLesson.Chapter.allCases) { chapter($0) }
            chosen.id(Self.chosenID)
        }
        .onChange(of: model.lessonsShown) {
            focusedRow = model.lessonIndex
            isTextFocused = true
        }
    }

    /// The chapter's lessons, numbered within it.
    private func chapter(_ chapter: TheoryLesson.Chapter) -> some View {
        let lessons = model.lessons.enumerated().filter { $0.element.chapter == chapter }
        return VStack(alignment: .leading, spacing: 8) {
            Text(chapter.title).font(.headline).accessibilityAddTraits(.isHeader)
            if chapter == .modes, let advice = model.modesAdvice {
                Text(advice).fixedSize(horizontal: false, vertical: true)
            }
            // Rows that wrap to the window's width, not a sideways scroller:
            // its scroll bar is hidden on a trackpad, so later lessons would
            // sit unseen past a small window's edge.
            ColumnsLayout(minimumWidth: 220) {
                ForEach(Array(lessons.enumerated()), id: \.element.element.id) { number, item in
                    row(index: item.offset, number: number + 1, lesson: item.element)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(chapter.title) lessons")
        }
    }

    /// The lesson at `index` on the path, the `number`th of its chapter.
    private func row(index: Int, number: Int, lesson: TheoryLesson) -> some View {
        let isChosen = index == model.lessonIndex
        let status = model.status(of: lesson)
        return Button {
            model.chooseLesson(index)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: Self.symbol(for: status))
                    .foregroundStyle(Self.color(for: status))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(number). \(lesson.title)")
                        .fixedSize(horizontal: false, vertical: true)
                    if let words = Self.words(for: status) { Text(words).font(.caption) }
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                isChosen ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear),
                in: .rect(cornerRadius: 8)
            )
            // The chosen row is edged in the label color over the faint
            // accent, as the circle's key is, so it holds whatever accent
            // the person chose: the accent alone is 1.5:1 in yellow.
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(
                        isChosen ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary),
                        lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .focused($focusedRow, equals: index)
        .accessibilityLabel("\(number). \(lesson.title)")
        .accessibilityValue(Self.words(for: status) ?? "Not started")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// A check when done, an arrow when next, a dashed ring not yet: no
    /// radio button's ring, empty or dotted, as the rows are lessons to
    /// open, not one choice of several.
    private static func symbol(for status: TheoryLesson.Status) -> String {
        switch status {
        case .done: "checkmark.circle.fill"
        case .next: "arrow.right.circle.fill"
        case .notStarted: "circle.dashed"
        }
    }

    /// A lesson done in the app's green, as a scale passed is; the next
    /// in the label color; one not started gray. Never the accent, which
    /// the person picks: a yellow arrow all but vanished. On the card,
    /// light and dark: done 4.5:1 and 8.3:1, not started 4.0:1 and 5.9:1,
    /// and next 14.0:1 and 7.7:1 on the chosen card's yellow fill.
    private static func color(for status: TheoryLesson.Status) -> Color {
        switch status {
        case .done: .success
        case .next: .primary
        case .notStarted: .secondary
        }
    }

    private static func words(for status: TheoryLesson.Status) -> String? {
        switch status {
        case .done: "Done"
        case .next: "Next"
        case .notStarted: nil
        }
    }

    @ViewBuilder
    private var chosen: some View {
        let lessons = model.lessons
        if lessons.indices.contains(model.lessonIndex) {
            let lesson = lessons[model.lessonIndex]
            VStack(alignment: .leading, spacing: 8) {
                Text(lesson.text).fixedSize(horizontal: false, vertical: true)
                    .accessibilityFocused($isTextFocused)
                if let figure = lesson.figure { self.figure(figure) }
                HStack(spacing: 16) {
                    if let hear = lesson.hear {
                        // Not prominent: the card's default button is the
                        // page's one, which Return presses.
                        Button(hear.label, systemImage: "play.fill") { listen(to: hear) }
                            .accessibilityLabel(Spelling.spoken(hear.label))
                    }
                    Toggle("Lesson done", isOn: done(lesson)).toggleStyle(.checkbox)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
        }
    }

    /// What a lesson draws under its text: for lesson 1, the natural notes
    /// to fret 12, E and F, B and C as diamonds, so its half steps show a
    /// fret apart where the page's neck shows only the chosen key, its
    /// names waiting, as the page's neck's do, while a Fretboard card asks
    /// what they would answer; for the major scale's, its steps up one
    /// string.
    @ViewBuilder
    private func figure(_ figure: TheoryLesson.Figure) -> some View {
        switch figure {
        case .naturalNotes:
            let notes = NaturalNotes.onTheNeck
            let place = { (note: FretNote) in "\(note.string)-\(note.fret)" }
            let hidesNames = model.cardPlace != nil && !model.isShowingAnswer
            FretboardView(
                notes: notes, frets: 0...12,
                summary: hidesNames
                    ? "Fretboard: the natural notes, frets 0 to 12, their names hidden until you show the card's answer"
                    : "Fretboard: the natural notes, frets 0 to 12; E to F and B to C are a fret apart, the other letters two; click a note to hear it",
                labels: hidesNames
                    ? [:]
                    : Dictionary(
                        uniqueKeysWithValues: notes.map { (place($0), NaturalNotes.name(of: $0)) }),
                marked: Set(notes.filter(NaturalNotes.isHalfStep).map(place)),
                markedAre: "E and F, B and C: a half step apart, with no note between",
                blanksAre: "Blank fret: a sharp or flat, between two letters",
                showsKey: true,
                play: { model.play(note: $0) })
            if hidesNames {
                Text("The lesson's note names are hidden until you show the card's answer.")
            }
        case .majorScaleSteps:
            MajorScaleStepsFigure()
        }
    }

    /// Whether `lesson` is done, as its Done box marks it.
    private func done(_ lesson: TheoryLesson) -> Binding<Bool> {
        Binding(
            get: { model.lessonsDone.contains(lesson.id) },
            set: { isDone in isDone ? model.markDone(lesson) : model.markNotDone(lesson) })
    }

    /// Plays the lesson's sound: a mode, shown, against major or minor or
    /// over its chords; or notes plucked in turn.
    private func listen(to hear: TheoryLesson.Hear) {
        switch hear.sound {
        case .comparison(let scale): play(.comparison, of: scale)
        case .chords(let scale): play(.chords(drone: false), of: scale)
        case .melody(let notes):
            // Not over backing chords left looping on the Modes view.
            listener.stop(givingClickBackTo: metronome)
            model.playMelody(notes)
        case .overDrones(let scales):
            listener.stop(givingClickBackTo: metronome)
            model.playOverDrones(scales)
        }
    }

    private func play(_ sound: StepSound, of scale: ModalScale) {
        model.showMode(scale)
        listener.play(sound, of: Hearable(scale), click: metronome)
    }
}

/// The major scale up the low E string from the open string, as the
/// lesson draws it: each note numbered from home on its fret, home in the
/// board's orange, and W or H over the step to the next.
private struct MajorScaleStepsFigure: View {
    private let notes = MajorScaleSteps.onTheLowE
    private let steps = MajorScaleSteps.steps
    private static let radius: CGFloat = 11

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in draw(in: &context, size) }
                .frame(height: 84)
                .accessibilityElement()
                .accessibilityLabel(summary)
                .accessibilityAddTraits(.isImage)
            Text("W: a whole step, two frets. H: a half step, one fret. Orange: home, 1 and 8.")
        }
    }

    /// "The major scale up the low E string: 1 on the open string, 2 at
    /// fret 2, … whole, whole, half, …".
    private var summary: String {
        let places = notes.map { note in
            note.fret == 0 ? "1 on the open string" : "\(note.number) at fret \(note.fret)"
        }
        let words = steps.map { $0 == .whole ? "whole" : "half" }
        return
            "The major scale up the low E string: \(places.joined(separator: ", ")); its steps \(words.joined(separator: ", "))"
    }

    private func draw(in context: inout GraphicsContext, _ size: CGSize) {
        let nut: CGFloat = 56
        let fretWidth = (size.width - nut - 8) / 12
        let stringY = size.height * 0.5
        let x = { (fret: Int) in fret == 0 ? nut - 20 : nut + (CGFloat(fret) - 0.5) * fretWidth }
        context.draw(
            Text("E").font(.callout).foregroundStyle(.secondary), at: CGPoint(x: 8, y: stringY))
        var lines = Path()
        lines.move(to: CGPoint(x: nut - 20, y: stringY))
        lines.addLine(to: CGPoint(x: nut + 12 * fretWidth, y: stringY))
        for fret in 1...12 {
            let fretX = nut + CGFloat(fret) * fretWidth
            lines.move(to: CGPoint(x: fretX, y: stringY - 14))
            lines.addLine(to: CGPoint(x: fretX, y: stringY + 14))
            context.draw(
                Text("\(fret)").font(.caption).foregroundStyle(.secondary),
                at: CGPoint(x: x(fret), y: stringY + 32))
        }
        context.stroke(lines, with: .color(.secondary), lineWidth: 1.5)
        var nutLine = Path()
        nutLine.move(to: CGPoint(x: nut, y: stringY - 14))
        nutLine.addLine(to: CGPoint(x: nut, y: stringY + 14))
        context.stroke(nutLine, with: .color(.primary), lineWidth: 5)
        for (step, pair) in zip(steps, zip(notes, notes.dropFirst())) {
            context.draw(
                Text(step.rawValue).font(.callout.weight(.semibold)),
                at: CGPoint(x: (x(pair.0.fret) + x(pair.1.fret)) / 2, y: stringY - 28))
        }
        for note in notes { drawNote(note, at: CGPoint(x: x(note.fret), y: stringY), in: &context) }
    }

    /// A note as the board draws it: home orange, an open string a ring.
    private func drawNote(
        _ note: MajorScaleSteps.Note, at center: CGPoint, in context: inout GraphicsContext
    ) {
        let isHome = note.number == 1 || note.number == 8
        let color = isHome ? FretboardView.home : context.environment.markAccent
        let dot = Path(
            ellipseIn: CGRect(
                x: center.x - Self.radius, y: center.y - Self.radius, width: Self.radius * 2,
                height: Self.radius * 2))
        if note.fret == 0 {
            context.fill(dot, with: .style(.background))
            context.stroke(dot, with: .color(isHome ? color : .primary), lineWidth: 2)
        } else {
            context.fill(dot, with: .color(color))
            // Edged in the label color, as the neck's are, whatever the
            // accent the person chose.
            if !isHome { context.edgeInLabelColor(dot) }
        }
        context.draw(
            Text("\(note.number)").font(
                .system(size: FretboardLayout.smallestLabel + 2, weight: .semibold)
            )
            .foregroundStyle(
                note.fret == 0 ? .primary : FretboardView.ink(on: color, in: context.environment)),
            at: center)
    }
}

/// The view's next lesson, named at the top of the page, past whose fold
/// the lessons sit, with a button that opens it there; none once every
/// lesson is done.
struct NextLesson: View {
    let model: LearnModel

    var body: some View {
        let lessons = model.lessons
        if let (index, lesson) = model.nextLesson {
            let number = lessons[...index].filter { $0.chapter == lesson.chapter }.count
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Label(
                    "Next lesson: \(lesson.title) (\(lesson.chapter.title), lesson \(number))",
                    systemImage: "book")
                Button("Show Lesson") { model.showLesson(index) }
                    .help("Choose the next lesson and scroll down to it")
            }
        }
    }
}

/// The lessons across the page, `width` wide, as the page opens after the
/// sample student marked the path's first `done` lessons done, `deck`'s
/// card asking beside them.
@MainActor
private func lessonsPreview(
    done: Int = 0, width: CGFloat = 712, deck: CardDeck = .due
) -> some View {
    let library = PreviewLibrary.empty()
    let model = LearnModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil),
        silent: true,
        preferences: PreferencesModel())
    model.refresh()
    for lesson in model.lessons.prefix(done) { model.markDone(lesson) }
    model.refresh()
    model.deck = deck
    return Lessons(model: model)
        .environment(ScaleListener(offline: true, pitchOfA: { .standard }))
        .environment(MetronomeModel(offline: true))
        .frame(width: width)
        .padding()
}

#Preview("None done") {
    lessonsPreview()
}

#Preview("Lesson 1 beside a Fretboard card asking") {
    lessonsPreview(deck: .fretboard)
}

#Preview("The major scale's steps") {
    lessonsPreview(done: 1)
}

#Preview("Two done") {
    lessonsPreview(done: 2)
}

#Preview("Two done, a yellow accent") {
    lessonsPreview(done: 2)
        .markAccent(.yellow)
}

#Preview("The Keys done, the Modes next") {
    lessonsPreview(done: TheoryLesson.keys.count + 1)
}

// The smallest window's page: 760 less the sidebar as it opens (240) and
// the page's margins (48).
#Preview("The smallest window") {
    lessonsPreview(width: 472)
}

#Preview("Next lesson, on Modes with Keys to do") {
    let library = PreviewLibrary.empty()
    let model = LearnModel(
        for: library.person, journal: library.journal, problems: library.problems.owned(by: nil),
        silent: true,
        preferences: PreferencesModel())
    model.refresh()
    model.showView(.modes)
    return NextLesson(model: model).frame(width: 712).padding()
}

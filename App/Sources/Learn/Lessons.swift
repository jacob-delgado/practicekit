import AudioEngine
import SwiftUI
import Theory

/// The lessons of what the page shows, Keys or Modes, each marked done,
/// next or neither, and the chosen lesson's text, with a sound to hear for
/// some of the modes' and a box to mark it done.
struct Lessons: View {
    @Bindable var model: LearnModel
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(model.showing.rawValue) Lessons").font(.headline)
            if model.showing == .modes, let advice = model.modesAdvice {
                Text(advice).fixedSize(horizontal: false, vertical: true)
            }
            // Rows that wrap to the window's width, not a sideways scroller:
            // its scroll bar is hidden on a trackpad, so later lessons would
            // sit unseen past a small window's edge.
            ColumnsLayout(minimumWidth: 220) {
                ForEach(Array(model.lessons.enumerated()), id: \.element.id) { index, lesson in
                    row(index: index, lesson: lesson)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("\(model.showing.rawValue) lessons")
            chosen
        }
    }

    private func row(index: Int, lesson: TheoryLesson) -> some View {
        let isChosen = index == model.lessonIndex
        let status = model.status(of: lesson)
        return Button {
            model.lessonIndex = index
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: Self.symbol(for: status))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(index + 1). \(lesson.title)")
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
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(
                        isChosen ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary),
                        lineWidth: isChosen ? 2 : 1)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(index + 1). \(lesson.title)")
        .accessibilityValue(Self.words(for: status) ?? "Not started")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// Filled with a check when done, a dot in a ring when next, an empty
    /// ring otherwise.
    private static func symbol(for status: TheoryLesson.Status) -> String {
        switch status {
        case .done: "checkmark.circle.fill"
        case .next: "smallcircle.filled.circle"
        case .notStarted: "circle"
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
                HStack(spacing: 16) {
                    if let hear = lesson.hear {
                        Button(hear.label, systemImage: "play.fill") { listen(to: hear) }
                            .buttonStyle(.borderedProminent)
                    }
                    Toggle("Done", isOn: done(lesson)).toggleStyle(.checkbox)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
        }
    }

    /// Shows the lesson's mode and plays it: against major or minor, or
    /// over its chords.
    private func done(_ lesson: TheoryLesson) -> Binding<Bool> {
        Binding(
            get: { model.lessonsDone.contains(lesson.id) },
            set: { isDone in isDone ? model.markDone(lesson) : model.markNotDone(lesson) })
    }

    private func listen(to hear: TheoryLesson.Hear) {
        model.showMode(for: hear)
        let sound: StepSound =
            switch hear.sound {
            case .comparison: .comparison
            case .chords: .chords(drone: false)
            }
        listener.play(sound, of: Hearable(hear.scale), click: metronome)
    }
}

/// The lessons of `showing` across the page, `width` wide, as the page
/// opens after the sample student marked the chapter's first `done`
/// lessons done.
@MainActor
private func lessonsPreview(
    _ showing: LearnModel.Showing, done: Int = 0, width: CGFloat = 712
) -> some View {
    let library = PreviewLibrary.empty()
    let model = LearnModel(journal: library.journal, problems: library.problems, silent: true)
    model.refresh(for: library.person)
    model.show(showing)
    for lesson in model.lessons.prefix(done) { model.markDone(lesson) }
    model.refresh(for: library.person)
    return Lessons(model: model)
        .environment(ScaleListener(offline: true))
        .environment(MetronomeModel(offline: true))
        .frame(width: width)
        .padding()
}

#Preview("Keys lessons, none done") {
    lessonsPreview(.keys)
}

#Preview("Keys lessons, two done") {
    lessonsPreview(.keys, done: 2)
}

#Preview("Modes lessons") {
    lessonsPreview(.modes)
}

#Preview("Modes lessons, three done") {
    lessonsPreview(.modes, done: 3)
}

// The smallest window's page: 760 less the sidebar as it opens (240) and
// the page's margins (48).
#Preview("Modes lessons, the smallest window") {
    lessonsPreview(.modes, width: 472)
}

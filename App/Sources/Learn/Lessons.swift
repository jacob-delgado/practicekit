import AudioEngine
import SwiftUI
import Theory

/// The lessons of what the page shows, Keys or Modes, and the chosen
/// lesson's text with a sound to hear for some of the modes'.
struct Lessons: View {
    @Bindable var model: LearnModel
    @Environment(ScaleListener.self) private var listener
    @Environment(MetronomeModel.self) private var metronome

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(model.showing.rawValue) Lessons").font(.headline)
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

    private func row(index: Int, lesson: LearnModel.Lesson) -> some View {
        let isChosen = index == model.lessonIndex
        return Button {
            model.lessonIndex = index
        } label: {
            Text("\(index + 1). \(lesson.title)")
                .fixedSize(horizontal: false, vertical: true)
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
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    @ViewBuilder
    private var chosen: some View {
        let lessons = model.lessons
        if lessons.indices.contains(model.lessonIndex) {
            let lesson = lessons[model.lessonIndex]
            VStack(alignment: .leading, spacing: 8) {
                Text(lesson.text).fixedSize(horizontal: false, vertical: true)
                if let hear = lesson.hear {
                    Button(hear.label, systemImage: "play.fill") { listen(to: hear) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tint.opacity(0.12), in: .rect(cornerRadius: 12))
        }
    }

    /// Shows the lesson's mode and plays it: against major or minor, or
    /// over its chords.
    private func listen(to hear: ModeLesson.Hear) {
        model.showMode(for: hear)
        let sound: StepSound =
            switch hear.sound {
            case .comparison: .comparison
            case .chords: .chords(drone: false)
            }
        listener.play(sound, of: Hearable(hear.scale), click: metronome)
    }
}

#Preview("Modes lessons") {
    let model = LearnModel(journal: nil, silent: true)
    model.show(.modes)
    return Lessons(model: model)
        .environment(ScaleListener(offline: true))
        .environment(MetronomeModel(offline: true))
        .frame(width: 720)
        .padding()
}

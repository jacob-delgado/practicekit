import SwiftUI

/// The lessons as a strip, and the chosen lesson's text.
struct Lessons: View {
    @Bindable var model: LearnModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Lessons").font(.headline)
            // Rows that wrap to the window's width, not a sideways scroller:
            // its scroll bar is hidden on a trackpad, so later lessons would
            // sit unseen past a small window's edge.
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 240), spacing: 8, alignment: .leading)],
                alignment: .leading, spacing: 4
            ) {
                Group {
                    ForEach(Array(LearnModel.lessons.enumerated()), id: \.offset) { index, lesson in
                        Button {
                            model.lesson = index
                        } label: {
                            Text("\(index + 1). \(lesson.title)")
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(
                                    index == model.lesson
                                        ? AnyShapeStyle(.tint.opacity(0.2)) : AnyShapeStyle(.clear),
                                    in: .rect(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(index == model.lesson ? .isSelected : [])
                    }
                }
            }
            Text(LearnModel.lessons[model.lesson].text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview("Lessons") {
    Lessons(model: LearnModel(journal: nil, silent: true))
        .frame(width: 600)
        .padding()
}

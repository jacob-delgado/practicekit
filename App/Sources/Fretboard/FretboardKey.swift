import SwiftUI

/// What a fretboard's marks mean, under the board: only the marks it
/// shows, drawn as the board draws them, so a beginner can read the board
/// without being told.
struct FretboardKey: View {
    /// A mark the board can show.
    enum Mark: CaseIterable {
        case home, finger, colorNote, added, faded

        var words: String {
            switch self {
            case .home: "Home note"
            case .finger: "Finger: 1 index, 2 middle, 3 ring, 4 little"
            case .colorNote: "Color note: it gives the mode its sound"
            case .added: "Added to the pentatonic box"
            case .faded: "More of the scale"
            }
        }
    }

    let marks: [Mark]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { entries }
            VStack(alignment: .leading, spacing: 4) { entries }
        }
        .font(.callout)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Key: " + marks.map(\.words).joined(separator: "; "))
    }

    private var entries: some View {
        ForEach(marks, id: \.self) { mark in
            HStack(spacing: 6) {
                symbol(of: mark).frame(width: 14, height: 14).accessibilityHidden(true)
                Text(mark.words).fixedSize()
            }
        }
    }

    @ViewBuilder
    private func symbol(of mark: Mark) -> some View {
        switch mark {
        case .home: Circle().fill(.orange)
        case .finger:
            Circle().fill(Color.accentColor)
                .overlay {
                    Text("1").font(.system(size: 9, weight: .semibold)).foregroundStyle(.white)
                }
        case .colorNote: Diamond().fill(.purple)
        case .added: RoundedRectangle(cornerRadius: 3).fill(Color.accentColor)
        case .faded: Circle().fill(Color.accentColor.opacity(0.25))
        }
    }
}

/// The color note's diamond, as the board draws it.
private struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.closeSubpath()
        }
    }
}

#Preview("Every mark") {
    FretboardKey(marks: FretboardKey.Mark.allCases)
        .frame(width: 852, alignment: .leading)
        .padding()
}

#Preview("Every mark, narrow") {
    FretboardKey(marks: FretboardKey.Mark.allCases)
        .frame(width: 380, alignment: .leading)
        .padding()
}

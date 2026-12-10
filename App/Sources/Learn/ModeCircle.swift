import SwiftUI
import Theory

/// The circle in the Modes view: each note a home for the mode shown, and
/// along an arc the seven modes made of its parent key's notes. Around the
/// arc the notes stay and home moves.
struct ModeCircle: View {
    let modal: ModalScale
    let chooseHome: (PitchClass) -> Void
    let choose: (ModalScale) -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let parent = Self.index(of: modal.parent.tonic)
            let family = modal.parent.modes
            ZStack {
                ArcBand(first: parent - 1, count: 7, inner: size * 0.25, outer: size * 0.37)
                    .fill(.tint.opacity(0.15))
                ArcBand(first: parent - 1, count: 7, inner: size * 0.25, outer: size * 0.37)
                    .stroke(.tint, lineWidth: 1.5)
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.12)
                // Each note, then the mode the arc captions it with, so
                // VoiceOver reads them in pairs round the circle.
                ForEach(Array(Key.circle.enumerated()), id: \.offset) { index, key in
                    homeButton(key)
                        .position(Self.point(center, radius: size * 0.31, index: index))
                    if let member = family.first(where: { $0.home == key.tonic }) {
                        caption(member)
                            .position(Self.point(center, radius: size * 0.45, index: index))
                    }
                }
                VStack(spacing: 0) {
                    Text(modal.notes[0]).font(.largeTitle.weight(.bold))
                    Text(modal.mode.name).font(.headline)
                    Text("shares its notes with \(modal.parent.name)").font(.callout)
                }
                .position(center)
                // One sentence, as the three lines read.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    Spelling.spoken("\(modal.name) shares its notes with \(modal.parent.name)")
                )
                .accessibilityAddTraits(.isStaticText)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(
            Spelling.spoken("Circle of fifths: \(modal.parent.name)'s family of modes"))
    }

    private static func index(of pitch: PitchClass) -> Int {
        Key.circle.firstIndex { $0.tonic == pitch } ?? 0
    }

    private static func point(_ center: CGPoint, radius: CGFloat, index: Int) -> CGPoint {
        let angle = Angle.degrees(Double(index) * 30 - 90)
        return CGPoint(
            x: center.x + radius * cos(angle.radians), y: center.y + radius * sin(angle.radians))
    }

    /// A note on the circle, which makes it home for the mode shown.
    private func homeButton(_ key: Key) -> some View {
        let isHome = key.tonic == modal.home
        let made = ModalScale(home: key.tonic, mode: modal.mode)
        let name = modal.homeName(key.tonic)
        return Button {
            chooseHome(key.tonic)
        } label: {
            Text(name)
                .font(.callout.weight(.semibold))
                .frame(width: 36, height: 30)
                .background(isHome ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .capsule)
                .foregroundStyle(isHome ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(makeHome(name, made))
        .accessibilityLabel(makeHome(name, made))
        .accessibilityAddTraits(isHome ? .isSelected : [])
    }

    /// "Make F♯ home: G♭ Lydian, F♯ written as G♭": the circle writes a
    /// note as the family does, and the scale it makes may be written the
    /// other way, with fewer sharps or flats. Naming the note, not a scale
    /// spelled from it, never names one that needs a double sharp.
    private func makeHome(_ name: String, _ made: ModalScale) -> String {
        let making = "Make \(name) home: \(made.name)"
        return made.notes[0] == name ? making : "\(making), \(name) written as \(made.notes[0])"
    }

    /// One of the parent key's modes, outside the arc on its home.
    private func caption(_ member: ModalScale) -> some View {
        let isShown = member.name == modal.name
        return Button {
            choose(member)
        } label: {
            VStack(spacing: 0) {
                Text(member.notes[0]).fontWeight(.semibold)
                Text(member.mode.name).font(.caption)
            }
            .padding(.horizontal, 3)
            .overlay {
                if isShown { RoundedRectangle(cornerRadius: 4).stroke(.tint, lineWidth: 2) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Spelling.spoken("\(member.name), which shares its notes with \(modal.parent.name)")
        )
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }
}

/// A band round the circle over `count` of its twelve places from `first`.
private struct ArcBand: Shape {
    let first: Int
    let count: Int
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let start = Angle.degrees(Double(first) * 30 - 90 - 15)
        let end = start + .degrees(Double(count) * 30)
        var path = Path()
        path.addArc(
            center: center, radius: outer, startAngle: start, endAngle: end, clockwise: false)
        path.addArc(
            center: center, radius: inner, startAngle: end, endAngle: start, clockwise: true)
        path.closeSubpath()
        return path
    }
}

/// The circle at the size the Modes view draws it, showing `mode` on
/// `home`.
@MainActor
private func modeCirclePreview(_ home: Int, _ mode: Mode) -> some View {
    ModeCircle(
        modal: ModalScale(home: PitchClass(home), mode: mode), chooseHome: { _ in },
        choose: { _ in }
    )
    .frame(width: 360, height: 360)
    .padding()
}

#Preview("G Mixolydian") {
    modeCirclePreview(7, .mixolydian)
}

#Preview("G Mixolydian, dark") {
    modeCirclePreview(7, .mixolydian)
        .preferredColorScheme(.dark)
}

#Preview("D Dorian: the same notes, home moved") {
    modeCirclePreview(2, .dorian)
}

#Preview("C♯ Phrygian: a black key") {
    modeCirclePreview(1, .phrygian)
}

import SwiftUI
import Theory

/// The circle in the Modes view: each note a key whose family of modes it
/// shows, as on the Keys circle, and along an arc the seven modes that
/// share the shown key's notes. Around the arc the notes stay and home
/// moves; another family turns the arc to it the short way round, and its
/// captions fade in, unless Reduce Motion is on.
struct ModeCircle: View {
    let modal: ModalScale
    let chooseFamily: (Key) -> Void
    let choose: (ModalScale) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the arc starts, in places round the circle: counted on past
    /// twelve, or back past nought, so it turns the short way.
    @State private var arcStart: Double

    init(
        modal: ModalScale, chooseFamily: @escaping (Key) -> Void,
        choose: @escaping (ModalScale) -> Void
    ) {
        self.modal = modal
        self.chooseFamily = chooseFamily
        self.choose = choose
        _arcStart = State(initialValue: Double(Self.index(of: modal.parent.tonic) - 1))
    }

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let family = modal.parent.modes
            ZStack {
                // Edged in the label color over a faint fill of the accent,
                // as the Keys circle marks its key's chords, so the arc is
                // told by its edge whatever accent the person chose: with
                // yellow, 15.0:1 against the light preview's white and
                // 12.7:1 against the dark window.
                ArcBand(first: arcStart, count: 7, inner: size * 0.25, outer: size * 0.37)
                    .fill(.tint.opacity(0.15))
                ArcBand(first: arcStart, count: 7, inner: size * 0.25, outer: size * 0.37)
                    .stroke(.primary, lineWidth: 1.5)
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.12)
                // Each note, then the mode the arc captions it with, so
                // VoiceOver reads them in pairs round the circle.
                ForEach(Array(Key.circle.enumerated()), id: \.offset) { index, key in
                    familyButton(key.tonic)
                        .position(Self.point(center, radius: size * 0.31, index: index))
                    if let member = family.first(where: { $0.home == key.tonic }) {
                        caption(member)
                            .position(Self.point(center, radius: size * 0.45, index: index))
                    }
                }
                .animation(reduceMotion ? nil : .smooth, value: modal.parent)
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
        .onChange(of: modal.parent.tonic) { old, new in
            withAnimation(reduceMotion ? nil : .smooth) {
                arcStart += Double(Key.circlePlaces(from: old, to: new))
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

    /// A note on the circle, which shows its major key's family: clicking
    /// the D beside "Dorian" shows D major's modes, not a mode the arc
    /// swings away to find. The shown family's key is ringed, a lighter
    /// mark than the shown mode's filled caption: the mode is what the
    /// panel shows, its key only where its notes come from. Ringed in the
    /// label color, which holds whatever the accent. Named as it
    /// is written, its hint says which family it shows, A♭ major's for a
    /// G♯.
    private func familyButton(_ pitch: PitchClass) -> some View {
        let isShownFamily = pitch == modal.parent.tonic
        let name = modal.circleName(pitch)
        let family = modal.familyKey(at: pitch)
        let shows = "Shows \(family.name)'s modes"
        return Button {
            chooseFamily(family)
        } label: {
            Text(name)
                .font(.callout.weight(.semibold))
                .frame(width: 36, height: 30)
                .overlay {
                    if isShownFamily { Capsule().strokeBorder(.primary, lineWidth: 1.5) }
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(shows)
        .accessibilityLabel(Spelling.spoken(name))
        .accessibilityHint(Spelling.spoken(shows))
        .accessibilityAddTraits(isShownFamily ? .isSelected : [])
    }

    /// One of the parent key's modes, outside the arc on its home; the
    /// shown mode filled, as the ladder fills its rung.
    private func caption(_ member: ModalScale) -> some View {
        let isShown = member.name == modal.name
        return Button {
            choose(member)
        } label: {
            VStack(spacing: 0) {
                Text(member.notes[0]).fontWeight(.semibold)
                Text(member.mode.name).font(.caption)
            }
            .padding(.horizontal, 4).padding(.vertical, 1)
            // A selected row's colors, as the ladder's, which keep white
            // text readable in Dark Mode.
            .background(
                isShown
                    ? AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor))
                    : AnyShapeStyle(.clear),
                in: .rect(cornerRadius: 4)
            )
            .foregroundStyle(
                isShown
                    ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                    : AnyShapeStyle(.primary)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            Spelling.spoken("\(member.name), which shares its notes with \(modal.parent.name)")
        )
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }
}

/// A band round the circle over `count` of its twelve places from `first`,
/// which turns as it changes.
private struct ArcBand: Shape {
    var first: Double
    let count: Int
    let inner: CGFloat
    let outer: CGFloat

    var animatableData: Double {
        get { first }
        set { first = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let start = Angle.degrees(first * 30 - 90 - 15)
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
        modal: ModalScale(home: PitchClass(home), mode: mode), chooseFamily: { _ in },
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

#Preview("G Mixolydian, a yellow accent") {
    modeCirclePreview(7, .mixolydian)
        .tint(.yellow)
}

#Preview("G Mixolydian, a yellow accent, dark") {
    modeCirclePreview(7, .mixolydian)
        .tint(.yellow)
        .preferredColorScheme(.dark)
}

#Preview("D Dorian: the same notes, home moved") {
    modeCirclePreview(2, .dorian)
}

#Preview("C♯ Phrygian: a black key") {
    modeCirclePreview(1, .phrygian)
}

import SwiftUI
import Theory

/// Twelve major keys round the outside, their relative minors inside; each
/// is a button that chooses its key, major or minor, and plays its chord.
/// Outside each, its count of sharps or flats, which its relative minor
/// shares; where the notes are written both ways, both counts, in the
/// names' order. The chosen key's chords are marked where they sit: I, IV
/// and V outside, ii, iii and vi inside them, one wedge, each written as
/// its chord row writes it; and vii° innermost, beside the minor on its
/// root, a button that plays it.
struct CircleOfFifths: View {
    let selected: Key
    /// The ring the chosen key is on: its major, or its relative minor.
    let ring: Key.Ring
    /// Plays a chord: the diminished one's, which no key chooses.
    let play: (Chord) -> Void
    let choose: (Key, Key.Ring) -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let keys = selected.circleKeys(on: ring)
            ZStack {
                // The outer outline inside the counts, as a clock's face
                // inside its numerals, so a count never reads as a degree
                // on the ring.
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.06)
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.2)
                ForEach(keys, id: \.self) { circleKey in
                    let angle = angle(of: circleKey.place)
                    if circleKey.ring == .major {
                        counts(circleKey).position(point(center, radius: size * 0.48, angle))
                        keyButton(circleKey).position(point(center, radius: size * 0.37, angle))
                    } else {
                        keyButton(circleKey).position(point(center, radius: size * 0.24, angle))
                    }
                }
                // After the keys, so VoiceOver reaches C at the top first.
                ForEach(
                    selected.circleChords(on: ring).filter { $0.ring == .innermost }, id: \.place
                ) { chord in
                    diminished(chord)
                        .position(point(center, radius: size * 0.12, angle(of: chord.place)))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Circle of fifths")
    }

    /// A major key's sharps or flats, outside it, and its other
    /// spelling's under them.
    @ViewBuilder
    private func counts(_ circleKey: CircleKey) -> some View {
        let marks = [circleKey.key.signatureMark, circleKey.otherKey?.signatureMark]
            .compactMap(\.self)
        if !marks.isEmpty {
            VStack(spacing: -2) {
                ForEach(marks, id: \.self) { Text($0) }
            }
            .font(.system(size: 11, weight: .medium)).monospacedDigit()
            .accessibilityHidden(true)
        }
    }

    /// What VoiceOver hears as a key's value: its sharps or flats, and the
    /// other spelling's: "5 flats: …; C♯ major: 7 sharps: …".
    private static func count(of key: Key, other: Key?) -> String {
        Spelling.spoken(
            ([key.signatureName] + (other.map { ["\($0.name): \($0.signatureName)"] } ?? []))
                .joined(separator: "; "))
    }

    /// Where `place` is round the circle, C at the top.
    private func angle(of place: Int) -> Angle { .degrees(Double(place) * 30 - 90) }

    /// The chosen key's diminished chord, innermost beside the minor on
    /// its root: not a key, so it chooses nothing, but it plays, as a
    /// chord tile does, and is marked as the key's other chords are.
    private func diminished(_ chord: CircleChord) -> some View {
        Button {
            play(chord.chord.chord)
        } label: {
            Text(chord.chord.name)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 4)
                .frame(height: 18)
                .modifier(InKey(isInKey: true))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .help(chord.chord.help)
        .accessibilityLabel(
            Spelling.spoken(chord: chord.chord.chord, as: chord.chord.name) + ", " + chord.role)
    }

    private func point(_ center: CGPoint, radius: CGFloat, _ angle: Angle) -> CGPoint {
        CGPoint(
            x: center.x + radius * cos(angle.radians), y: center.y + radius * sin(angle.radians))
    }

    /// A key on the circle; where the same notes are also written the
    /// other way (F♯ and G♭), that name sits small beneath it. Marked
    /// where it is one of the chosen key's chords.
    private func keyButton(_ circleKey: CircleKey) -> some View {
        let minor = circleKey.ring == .relativeMinor
        let key = circleKey.key
        let also = circleKey.otherName
        let count = Self.count(of: key, other: circleKey.otherKey)
        // By its notes: C♯ major is chosen on the button that writes it D♭.
        let isSelected = key.tonic == selected.tonic && circleKey.ring == ring
        return Button {
            choose(key, circleKey.ring)
        } label: {
            VStack(spacing: -2) {
                Text(circleKey.name)
                    .font(minor ? .caption.weight(.medium) : .callout.weight(.semibold))
                if let also {
                    // The button's own color: secondary gray fails
                    // contrast this small.
                    Text(also).font(.system(size: 10, weight: .medium))
                }
            }
            // A key written both ways a little shorter than two lines'
            // room, so the bottom of the circle, where they sit, never
            // crowds its outlines.
            .frame(
                width: minor ? 34 : 40, height: also == nil ? (minor ? 26 : 32) : (minor ? 30 : 36)
            )
            .modifier(InKey(isInKey: circleKey.chord != nil))
            // A selected row's colors, which keep white text readable in
            // Dark Mode, where the accent is too light for it.
            .background(
                isSelected
                    ? AnyShapeStyle(Color(nsColor: .selectedContentBackgroundColor))
                    : AnyShapeStyle(.clear),
                in: .capsule
            )
            .foregroundStyle(
                isSelected
                    ? AnyShapeStyle(Color(nsColor: .alternateSelectedControlTextColor))
                    : AnyShapeStyle(.primary)
            )
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Spelling.spoken(Self.chosen(by: circleKey)))
        // What it is to the chosen key first, as the marking shows it, and
        // how its chord row writes it where that isn't the key's name.
        .accessibilityValue(
            Spelling.spoken(
                circleKey.chord.map { "\($0.role)\(Self.written(circleKey)); \(count)" } ?? count)
        )
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The key a button chooses, as its own name and its other one: "C♯
    /// minor, relative of E major", "F♯ major, also written G♭ major".
    /// The chord row's spelling, which the button may show instead (D♭m
    /// beside C♭ major), is ``written(_:)``'s to say.
    private static func chosen(by circleKey: CircleKey) -> String {
        let key = circleKey.key
        guard circleKey.ring == .relativeMinor else {
            return "\(key.tonicName) major"
                + (circleKey.otherKey.map { ", also written \($0.tonicName) major" } ?? "")
        }
        return "\(key.relativeMinorName) minor, relative of \(key.name)"
            + (circleKey.otherKey.map { ", also written \($0.relativeMinorName) minor" } ?? "")
    }

    /// ", written D♭ minor" where the button shows the chord row's name
    /// for a key the circle names otherwise; nothing where they agree.
    private static func written(_ circleKey: CircleKey) -> String {
        let minor = circleKey.ring == .relativeMinor
        let own = minor ? circleKey.key.relativeMinorName + "m" : circleKey.key.tonicName
        guard circleKey.name != own else { return "" }
        return
            ", written \(minor ? "\(circleKey.name.dropLast()) minor" : "\(circleKey.name) major")"
    }
}

/// One of the chosen key's chords, outlined in the label color over a
/// faint fill of the accent, so the wedge is told by its outline whatever
/// accent the person chose, and never reads as the accent-colored focus
/// ring. The outline measured 15.7:1 against the light preview's white
/// (about 13:1 on the window's gray) and 12.5:1 against the dark window,
/// with the blue accent and with yellow alike, as it never takes the
/// accent: over the 3:1 a mark needs. On the selected key it takes the
/// selection's white text color.
private struct InKey: ViewModifier {
    let isInKey: Bool

    func body(content: Content) -> some View {
        content
            .background(
                isInKey ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.clear), in: .capsule
            )
            .overlay {
                if isInKey { Capsule().strokeBorder(.primary, lineWidth: 1.5) }
            }
    }
}

/// The circle at the size the Keys view draws it, `key` chosen on `ring`.
@MainActor
private func circlePreview(_ key: Key, on ring: Key.Ring = .major) -> some View {
    CircleOfFifths(selected: key, ring: ring, play: { _ in }, choose: { _, _ in })
        .frame(width: 320, height: 320)
        .padding()
}

#Preview("G chosen") {
    circlePreview(Key(PitchClass(7)))
}

#Preview("G chosen, dark") {
    circlePreview(Key(PitchClass(7)))
        .preferredColorScheme(.dark)
}

#Preview("E minor chosen, inside G") {
    circlePreview(Key(PitchClass(7)), on: .relativeMinor)
}

#Preview("C chosen, at the top") {
    circlePreview(Key(PitchClass(0)))
}

#Preview("F♯ chosen: written both ways") {
    circlePreview(Key(PitchClass(6)))
}

#Preview("C♯ chosen: written large on D♭'s button") {
    circlePreview(Key(named: "C♯") ?? Key(PitchClass(1)))
}

#Preview("G♭ chosen: written large on F♯'s button") {
    circlePreview(Key(named: "G♭") ?? Key(PitchClass(6)))
}

#Preview("G chosen, a yellow accent") {
    circlePreview(Key(PitchClass(7)))
        .tint(.yellow)
}

#Preview("G chosen, a yellow accent, dark") {
    circlePreview(Key(PitchClass(7)))
        .tint(.yellow)
        .preferredColorScheme(.dark)
}

#Preview("C♭ chosen: F♭ and D♭m over E and C♯m") {
    circlePreview(Key(named: "C♭") ?? Key(PitchClass(11)))
}

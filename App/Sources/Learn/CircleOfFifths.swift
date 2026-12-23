import SwiftUI
import Theory

/// Twelve major keys round the outside, their relative minors inside; each
/// is a button that chooses its key, major or minor, and plays its chord.
/// Outside each, its count of sharps or flats, which its relative minor
/// shares; where the notes are written both ways, both counts, in the
/// names' order.
struct CircleOfFifths: View {
    let selected: Key
    /// The ring the chosen key is on: its major, or its relative minor.
    let ring: Key.Ring
    let choose: (Key, Key.Ring) -> Void

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let center = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            ZStack {
                Circle().strokeBorder(.quaternary, lineWidth: 1)
                Circle().strokeBorder(.quaternary, lineWidth: 1).padding(size * 0.2)
                ForEach(Array(Key.circle.enumerated()), id: \.offset) { index, circleKey in
                    let angle = Angle.degrees(Double(index) * 30 - 90)
                    let (key, other) = spelled(circleKey)
                    let count = Self.count(of: key, other: other)
                    let marks = [key.signatureMark, other?.signatureMark].compactMap(\.self)
                    if !marks.isEmpty {
                        VStack(spacing: -2) {
                            ForEach(marks, id: \.self) { Text($0) }
                        }
                        .font(.caption2.weight(.medium)).monospacedDigit()
                        .accessibilityHidden(true)
                        .position(point(center, radius: size * 0.47, angle))
                    }
                    keyButton(
                        key, label: key.tonicName, also: other?.tonicName, count: count,
                        on: .major
                    )
                    .position(point(center, radius: size * 0.38, angle))
                    keyButton(
                        key, label: key.relativeMinorName + "m",
                        also: other.map { $0.relativeMinorName + "m" }, count: count,
                        on: .relativeMinor
                    )
                    .position(point(center, radius: size * 0.25, angle))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Circle of fifths")
    }

    /// The circle's key as the chosen key writes it, large, and its other
    /// spelling, small: G♭ over F♯ once G♭ major is chosen.
    private func spelled(_ circleKey: Key) -> (key: Key, other: Key?) {
        guard let enharmonic = circleKey.enharmonic, enharmonic == selected else {
            return (circleKey, circleKey.enharmonic)
        }
        return (enharmonic, circleKey)
    }

    /// What VoiceOver hears as a key's value: its sharps or flats, and the
    /// other spelling's: "5 flats: …; C♯ major: 7 sharps: …".
    private static func count(of key: Key, other: Key?) -> String {
        Spelling.spoken(
            ([key.signatureName] + (other.map { ["\($0.name): \($0.signatureName)"] } ?? []))
                .joined(separator: "; "))
    }

    private func point(_ center: CGPoint, radius: CGFloat, _ angle: Angle) -> CGPoint {
        CGPoint(
            x: center.x + radius * cos(angle.radians), y: center.y + radius * sin(angle.radians))
    }

    /// A key on the circle's `ring`; where the same notes are also written
    /// the other way (F♯ and G♭), that spelling sits small beneath it.
    private func keyButton(
        _ key: Key, label: String, also: String?, count: String, on ring: Key.Ring
    ) -> some View {
        let minor = ring == .relativeMinor
        // By its notes: C♯ major is chosen on the button that writes it D♭.
        let isSelected = key.tonic == selected.tonic && ring == self.ring
        return Button {
            choose(key, ring)
        } label: {
            VStack(spacing: -2) {
                Text(label)
                    .font(minor ? .caption.weight(.medium) : .callout.weight(.semibold))
                if let also {
                    // The button's own color: secondary gray fails
                    // contrast this small.
                    Text(also).font(.system(size: 10, weight: .medium))
                }
            }
            .frame(
                width: minor ? 36 : 40, height: also == nil ? (minor ? 26 : 32) : (minor ? 32 : 40)
            )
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
        .accessibilityLabel(
            Spelling.spoken(
                minor
                    ? "\(key.relativeMinorName) minor, relative of \(key.name)"
                        + (also.map { ", also written \($0.dropLast()) minor" } ?? "")
                    : key.name + (also.map { ", also written \($0) major" } ?? ""))
        )
        .accessibilityValue(count)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The circle at the size the Keys view draws it, `key` chosen on `ring`.
@MainActor
private func circlePreview(_ key: Key, on ring: Key.Ring = .major) -> some View {
    CircleOfFifths(selected: key, ring: ring) { _, _ in }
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

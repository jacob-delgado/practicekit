import SwiftUI
import Theory

/// A home note, all twelve in sight: two rows of six segments, so a black
/// key fits both its names. Segments rather than a pop-up menu, whose
/// missing show-menu action fails the accessibility audit.
struct HomeNotePicker: View {
    @Binding var selection: PitchClass

    var body: some View {
        let chosen = selection
        VStack(alignment: .leading) {
            row(0..<6, chosen: chosen)
            row(6..<12, chosen: chosen)
        }
    }

    /// The home notes in `pitches`, as segments of one row, named by its
    /// ends so that VoiceOver tells the two rows apart.
    private func row(_ pitches: Range<Int>, chosen: PitchClass) -> some View {
        let homes = pitches.map(PitchClass.init)
        let ends = [homes.first, homes.last].compactMap { $0.map { Key($0).tonicName } }
        return Picker(
            "Home note, \(ends.joined(separator: " to "))",
            selection: Binding<PitchClass?>(
                get: { homes.contains(chosen) ? chosen : nil },
                set: { if let new = $0 { selection = new } })
        ) {
            ForEach(homes, id: \.self) { Text(Self.name($0)).tag(Optional($0)) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        // At the width it draws: a wider frame centers the segments in it,
        // and what sits beside the rows then misses their edge.
        .fixedSize()
        .accessibilityIdentifier("Key")
    }

    /// The home note as the circle writes it, a black key's other name after.
    private static func name(_ home: PitchClass) -> String {
        let written = Key(home).tonicName
        let other = [home.name(flats: false), home.name(flats: true)].first { $0 != written }
        return other.map { "\(written)/\($0)" } ?? written
    }
}

#Preview("A chosen") {
    @Previewable @State var home = PitchClass(9)
    HomeNotePicker(selection: $home)
        .padding()
}

#Preview("A black key chosen") {
    @Previewable @State var home = PitchClass(1)
    HomeNotePicker(selection: $home)
        .padding()
}

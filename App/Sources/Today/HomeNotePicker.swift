import SwiftUI
import Theory

/// A home note, all twelve in sight: two rows of six segments, so a black
/// key fits both its names. Segments rather than a pop-up menu, whose
/// missing show-menu action fails the accessibility audit.
struct HomeNotePicker: View {
    @Binding var selection: PitchClass

    var body: some View {
        let chosen = selection
        VStack(alignment: .trailing) {
            row(0..<6, chosen: chosen)
            row(6..<12, chosen: chosen)
        }
    }

    /// The home notes in `pitches`, as segments of one row.
    private func row(_ pitches: Range<Int>, chosen: PitchClass) -> some View {
        let homes = pitches.map(PitchClass.init)
        return Picker(
            "Home note",
            selection: Binding<PitchClass?>(
                get: { homes.contains(chosen) ? chosen : nil },
                set: { if let new = $0 { selection = new } })
        ) {
            ForEach(homes, id: \.self) { Text(Self.name($0)).tag(Optional($0)) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 400)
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

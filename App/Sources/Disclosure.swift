import SwiftUI

/// What's folded under a title, opened and closed from the title as well
/// as its arrow, as a Mac disclosure's is (Finder's Get Info): SwiftUI's
/// `DisclosureGroup` opens only from its arrow, and a title that looks
/// like it opens the group and doesn't reads as broken. Every disclosure
/// in the app is one, so they all open alike. What it folds starts under
/// its title's words, as a Mac disclosure's does, where SwiftUI's centers
/// content narrower than itself.
/// VoiceOver reads it as the system's disclosure, with whether it's open,
/// and Full Keyboard Access reaches its arrow.
struct Disclosure<Label: View, Content: View>: View {
    @Binding var isExpanded: Bool
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    /// How far the title's words start from the arrow's edge, as the
    /// system draws them: what it folds starts there.
    @State private var titleInset: CGFloat = 0

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            content()
                .padding(.leading, titleInset)
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            label()
                .contentShape(.rect)
                .onTapGesture { withAnimation { isExpanded.toggle() } }
                .onGeometryChange(for: CGFloat.self) {
                    $0.frame(in: .named(disclosureSpace)).minX
                } action: {
                    titleInset = $0
                }
        }
        .coordinateSpace(.named(disclosureSpace))
    }
}

/// A disclosure's own space, where its title is measured: a nested one's
/// is the nearest.
private let disclosureSpace = "Disclosure"

extension Disclosure where Label == Text {
    /// One titled in plain words: "Show values".
    init(
        _ title: LocalizedStringKey, isExpanded: Binding<Bool>,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(isExpanded: isExpanded, content: content) { Text(title) }
    }
}

#Preview("Closed") {
    @Previewable @State var isExpanded = false
    Disclosure("Show values", isExpanded: $isExpanded) {
        LabeledContent("Dec 3", value: "12 of 15 min planned")
    }
    .frame(width: 400, alignment: .leading)
    .padding()
}

#Preview("Open, under a heading's title") {
    @Previewable @State var isExpanded = true
    Disclosure(isExpanded: $isExpanded) {
        Text("Start with your first finger on the 3rd fret of the low E string.")
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 6)
    } label: {
        Text("How to play it").font(.headline)
    }
    .frame(width: 400, alignment: .leading)
    .padding()
}

#Preview("Open, values under the title") {
    @Previewable @State var isExpanded = true
    Disclosure("Show values", isExpanded: $isExpanded) {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent("Dec 3", value: "12 of 15 min planned")
            LabeledContent("Dec 4", value: "20 min, none planned")
        }
    }
    .frame(width: 400, alignment: .leading)
    .padding()
}

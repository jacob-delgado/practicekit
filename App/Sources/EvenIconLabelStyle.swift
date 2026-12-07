import SwiftUI

/// An icon-only label whose icon sits in a square of its own, so buttons
/// side by side stand as tall as each other: a bordered button takes its
/// glyph's height, and SF Symbols' minus is shorter than its plus. The
/// title stays the button's name, as with `.iconOnly`.
struct EvenIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label {
            configuration.title
        } icon: {
            configuration.icon.frame(width: 14, height: 14)
        }
        .labelStyle(.iconOnly)
    }
}

extension LabelStyle where Self == EvenIconLabelStyle {
    /// Icon only, in a square: for a pair like Slower and Faster.
    static var evenIcon: EvenIconLabelStyle { EvenIconLabelStyle() }
}

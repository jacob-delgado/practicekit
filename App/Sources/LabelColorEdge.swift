import SwiftUI

extension EnvironmentValues {
    /// The accent a drawing fills its marks with: the person's, set in
    /// System Settings. A drawing that resolves its fill to choose a
    /// digit's ink (``FretboardView/ink(on:in:)``) can't take `.tint`,
    /// which resolves to no color, so it reads this instead, and a
    /// preview sets it to show a yellow or graphite accent.
    @Entry var markAccent: Color = .accentColor
}

extension View {
    /// Fills the drawings' marks with `accent`, as a person who chose it
    /// in System Settings sees them, and tints the controls alike.
    func markAccent(_ accent: Color) -> some View {
        environment(\.markAccent, accent).tint(accent)
    }
}

extension GraphicsContext {
    /// A label-color line just inside `shape`'s edge: the second cue a
    /// mark filled with the accent needs, as the person picks the accent,
    /// and a yellow fill all but vanishes on the window (App/CLAUDE.md,
    /// *Never draw text or a lone mark in the accent color*). Softened,
    /// so a dot doesn't read as a sticker: over a yellow fill, drawn whole,
    /// as on a Retina screen, it is #685300, 6.8:1 on the neck's board and
    /// 7.4:1 on the window light, and 14.3:1 on the window dark; as drawn
    /// at 1x, in the yellow previews of the neck and the chord boxes, its
    /// darkest pixel measured 5.8:1 and 5.3:1 light, 11.0:1 and 10.4:1
    /// dark, against the 3:1 a mark needs.
    func edgeInLabelColor(_ shape: Path) {
        var inside = self
        inside.clip(to: shape)
        inside.stroke(shape, with: .color(.primary.opacity(0.7)), lineWidth: 2)
    }
}

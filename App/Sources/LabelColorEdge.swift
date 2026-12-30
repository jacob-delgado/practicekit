import SwiftUI

extension GraphicsContext {
    /// A label-color line just inside `shape`'s edge: the second cue a
    /// mark filled with the accent needs, as the person picks the accent,
    /// and a yellow fill all but vanishes on the window (App/CLAUDE.md,
    /// *Never draw text or a lone mark in the accent color*).
    func edgeInLabelColor(_ shape: Path) {
        var inside = self
        inside.clip(to: shape)
        inside.stroke(shape, with: .color(.primary), lineWidth: 2)
    }
}

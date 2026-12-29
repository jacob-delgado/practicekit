import SwiftUI

/// A scroll view's signs that more of it is below what shows: its scroll
/// bar, always drawn, flashing each time its content begins to run past
/// it, and its last line fading where more is below, a sign that stays
/// where the Mac hides scroll bars until a scroll, as with a trackpad.
struct ShowsMoreBelow: ViewModifier {
    /// Counts the times the content began to run past what shows, each
    /// flashing the scroll bar.
    @State private var runsPast = 0
    /// Whether more of the content is below what shows.
    @State private var moreBelow = false

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.visible, axes: .vertical)
            .scrollIndicatorsFlash(trigger: runsPast)
            .onScrollGeometryChange(for: Bool.self, of: Self.runsPastWhatShows) { _, runsPast in
                if runsPast { self.runsPast += 1 }
            }
            .onScrollGeometryChange(for: Bool.self, of: Self.hasMoreBelow) { _, more in
                moreBelow = more
            }
            .mask { fadingWhereMoreIsBelow }
    }

    /// Whether the content is taller than the room it shows in.
    private static func runsPastWhatShows(_ geometry: ScrollGeometry) -> Bool {
        geometry.contentSize.height + geometry.contentInsets.top + geometry.contentInsets.bottom
            > geometry.containerSize.height + 0.5
    }

    /// Whether some of the content is below what shows.
    private static func hasMoreBelow(_ geometry: ScrollGeometry) -> Bool {
        geometry.visibleRect.maxY < geometry.contentSize.height - 1
    }

    /// The content's mask: whole, but for its last line fading out where
    /// more is below.
    private var fadingWhereMoreIsBelow: some View {
        VStack(spacing: 0) {
            Rectangle()
            LinearGradient(
                colors: [.black, .black.opacity(moreBelow ? 0.1 : 1)], startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 20)
        }
    }
}

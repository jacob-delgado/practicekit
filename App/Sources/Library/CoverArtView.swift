import Library
import SwiftUI

/// A song's artwork in a rounded square, `size` points across, or, where
/// it has none or its artwork can't be read, a symbol: on a gray tile of
/// the artwork's shape, or alone, as a sidebar row's icon is
/// (``Fallback``). Decorative: the song's name always sits beside it. The
/// artwork is decoded at the size drawn, never whole.
struct CoverArtView: View {
    let cover: CoverArtFile?
    let fallbackSymbol: String
    let size: CGFloat
    /// How the symbol is drawn where there's no artwork to show.
    var fallback: Fallback = .onATile
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    var body: some View {
        drawn
            .accessibilityHidden(true)
            .task(id: Drawn(cover: cover, pixels: pixels)) { image = await thumbnail() }
    }

    /// The artwork, or the symbol as `fallback` draws it.
    @ViewBuilder private var drawn: some View {
        if let image {
            Image(decorative: image, scale: displayScale).resizable().scaledToFill()
                .frame(width: size, height: size)
                .clipShape(.rect(cornerRadius: size * 0.15))
        } else {
            switch fallback {
            case .onATile:
                tile
                    .frame(width: size, height: size)
                    .clipShape(.rect(cornerRadius: size * 0.15))
            case .alone:
                // As wide as the artwork, as tall as the symbol is drawn:
                // a sidebar set to Large draws it taller than a square
                // of the artwork's would hold.
                Image(systemName: fallbackSymbol).frame(width: size)
            }
        }
    }

    /// How a song with no artwork, or artwork that can't be read, is
    /// drawn.
    enum Fallback {
        /// The symbol on a gray square, the artwork's shape and size.
        case onATile
        /// The symbol alone, in the style of what holds it: a sidebar
        /// row's icon, which the system tints with the accent, draws white
        /// on the selection, and sizes with the sidebar's icon size; or
        /// a list's row, where the song's name beside it says the same.
        case alone
    }

    /// The symbol on a gray square, the artwork's shape and size: the
    /// symbol, a graphic, at 3.8:1 on it in light and 4.9:1 in dark at the
    /// player's size, and 5.1:1 and 4.2:1 on Today's card, measured in the
    /// previews' renders (2026-12-30), over the 3:1 a graphic needs.
    private var tile: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: size * 0.5))
                    .foregroundStyle(.secondary)
            }
    }

    /// The pixels across the cover is drawn at on this screen; one for a
    /// size that draws nothing.
    private var pixels: Int {
        let drawn = (size * displayScale).rounded(.up)
        guard drawn.isFinite, drawn >= 1 else { return 1 }
        return Int(min(drawn, 4096))
    }

    /// What is drawn, which a new cover, one saved over the old among
    /// them, or a new screen reads again.
    private struct Drawn: Equatable {
        let cover: CoverArtFile?
        let pixels: Int
    }

    private func thumbnail() async -> CGImage? {
        guard let cover else { return nil }
        do {
            return try await CoverArt.thumbnail(of: cover.url, fitting: pixels)
        } catch {
            // A cover that can't be read shows the symbol, as a song with
            // none does; finding cover art looks for it again.
            return nil
        }
    }
}

#Preview("No artwork, at the player's size") {
    CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 56)
        .padding()
}

#Preview("No artwork, a sidebar row's size") {
    CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 18)
        .padding()
}

#Preview("With artwork, at the player's size") {
    CoverArtView(cover: previewCoverArt(), fallbackSymbol: "music.note", size: 56)
        .padding()
}

#Preview("With artwork, a sidebar row's size") {
    CoverArtView(cover: previewCoverArt(), fallbackSymbol: "music.note", size: 18)
        .padding()
}

#Preview("No artwork, at the player's size, dark") {
    CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 56)
        .padding()
        .preferredColorScheme(.dark)
}

#Preview("No artwork, alone, a sidebar row's size") {
    CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 18, fallback: .alone)
        .padding()
}

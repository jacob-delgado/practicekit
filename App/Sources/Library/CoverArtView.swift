import AppKit
import Library
import SwiftUI

/// A song's artwork, or a symbol when it has none, in a rounded square.
/// Decorative: the song's name always sits beside it. The artwork is
/// decoded at the size drawn, never whole.
struct CoverArtView: View {
    let cover: CoverArtFile?
    let fallbackSymbol: String
    let size: CGFloat
    /// How the symbol is drawn where there's no artwork to show.
    var fallback: Fallback = .onATile
    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: displayScale).resizable().scaledToFill()
            } else {
                switch fallback {
                case .onATile: tile
                case .alone: Image(systemName: fallbackSymbol)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.15))
        .accessibilityHidden(true)
        .task(id: Drawn(cover: cover, pixels: pixels)) { image = await thumbnail() }
    }

    /// How a song with no artwork, or artwork that can't be read, is
    /// drawn.
    enum Fallback {
        /// The symbol on a gray square, the artwork's shape and size.
        case onATile
        /// The symbol alone, in the style of what holds it: a sidebar
        /// row's icon, which the system tints with the accent, and draws
        /// white on the selection.
        case alone
    }

    /// The symbol on a gray square, the artwork's shape and size.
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

/// A made-up album cover, drawn and saved in the temporary folder for
/// previews; nil when it can't be saved.
@MainActor
private func sampleArtwork() -> CoverArtFile? {
    let cover = LinearGradient(
        colors: [.orange, .purple], startPoint: .topLeading, endPoint: .bottomTrailing
    )
    .frame(width: 256, height: 256)
    guard let tiff = ImageRenderer(content: cover).nsImage?.tiffRepresentation,
        let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
    else { return nil }
    let url = URL.temporaryDirectory.appending(path: "PreviewCoverArt.png")
    do {
        try png.write(to: url)
    } catch {
        // Without its file the preview shows the symbol, which says so.
        return nil
    }
    return CoverArtFile(at: url)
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
    CoverArtView(cover: sampleArtwork(), fallbackSymbol: "music.note", size: 56)
        .padding()
}

#Preview("With artwork, a sidebar row's size") {
    CoverArtView(cover: sampleArtwork(), fallbackSymbol: "music.note", size: 18)
        .padding()
}

#Preview("No artwork, at the player's size, dark") {
    CoverArtView(cover: nil, fallbackSymbol: "music.note", size: 56)
        .padding()
        .preferredColorScheme(.dark)
}

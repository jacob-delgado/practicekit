import AppKit
import SwiftUI

/// A song's artwork, or a symbol when it has none, in a rounded square.
/// Decorative: the song's name always sits beside it.
struct CoverArtView: View {
    let url: URL?
    let fallbackSymbol: String
    let size: CGFloat

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Image(systemName: fallbackSymbol)
                    .font(.system(size: size * 0.5))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.rect(cornerRadius: size * 0.15))
        .accessibilityHidden(true)
    }
}

/// A made-up album cover, drawn and saved in the temporary folder for
/// previews; nil when it can't be saved.
@MainActor
private func sampleArtwork() -> URL? {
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
    return url
}

#Preview("No artwork, at the player's size") {
    CoverArtView(url: nil, fallbackSymbol: "music.note", size: 56)
        .padding()
}

#Preview("No artwork, a sidebar row's size") {
    CoverArtView(url: nil, fallbackSymbol: "music.note", size: 18)
        .padding()
}

#Preview("Stems missing, a sidebar row's size") {
    CoverArtView(url: nil, fallbackSymbol: "music.note.slash", size: 18)
        .padding()
}

#Preview("With artwork, at the player's size") {
    CoverArtView(url: sampleArtwork(), fallbackSymbol: "music.note", size: 56)
        .padding()
}

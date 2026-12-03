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

#Preview {
    CoverArtView(url: nil, fallbackSymbol: "music.note", size: 72)
}

import AppKit
import Library
import SwiftUI

/// A made-up album cover, drawn and saved in the temporary folder for
/// previews; nil when it can't be saved.
@MainActor
func previewCoverArt() -> CoverArtFile? {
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

extension PreviewLibrary {
    /// The sample songs, the second with a cover (``previewCoverArt()``)
    /// and the rest without, as a library mostly is.
    static var songsOneWithArtwork: [Song] {
        songs.enumerated().map { index, song in
            guard index == 1 else { return song }
            return Song(
                id: song.id, folder: song.folder, stems: song.stems, facts: song.facts,
                coverArt: previewCoverArt())
        }
    }
}

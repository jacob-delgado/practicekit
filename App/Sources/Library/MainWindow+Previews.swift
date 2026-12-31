import Library
import SwiftUI

// The main window's previews: empty, with songs, at its smallest and
// with a save that failed. MainWindow.swift keeps the window.
//
// Debug only, as `OpenLibrary.empty()` is: Swift type-checks a preview in
// every build.
#if DEBUG
    #Preview("Empty library") {
        mainWindowPreview()
    }

    #Preview("Empty library, dark") {
        mainWindowPreview()
            .preferredColorScheme(.dark)
    }

    #Preview("Empty library, the smallest window") {
        mainWindowPreview(width: 760, height: 560)
    }

    #Preview("A library of songs") {
        mainWindowPreview(songs: PreviewLibrary.songs)
    }

    #Preview("A library of songs, the smallest window") {
        mainWindowPreview(songs: PreviewLibrary.songs, width: 760, height: 560)
    }

    #Preview("A song that can't play") {
        mainWindowPreview(
            songs: PreviewLibrary.songs, showing: .song(PreviewLibrary.stemsDeletedSong.id))
    }

    #Preview("No song chosen") {
        mainWindowPreview(songs: PreviewLibrary.songs, showing: nil)
    }

    #Preview("No song chosen, a song practiced") {
        mainWindowPreview(
            songs: PreviewLibrary.songs, showing: nil, practiced: PreviewLibrary.typicalSong)
    }

    #Preview("No song chosen, no songs yet") {
        mainWindowPreview(showing: nil)
    }

    #Preview("A save that failed, said in the window") {
        mainWindowPreview(songs: PreviewLibrary.songs) { problems in
            problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }
        }
    }
#endif

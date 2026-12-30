import SwiftUI

/// What a window shows while its library is first read, before any screen
/// can: nothing for a second, as a read that quick would only flash, then
/// that the library is being read, so a slow or sleeping drive never
/// leaves the window blank, and that songs added meanwhile wait for it.
struct LibraryReading: View {
    /// The songs added that wait to import until the library is read.
    let songsToImport: Int
    @State private var isShown = false

    var body: some View {
        Group {
            if isShown {
                VStack(spacing: 12) {
                    ProgressView()
                        .accessibilityHidden(true)
                    Text("Reading your library…").font(.title3)
                    if songsToImport > 0 {
                        Text(waiting)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding()
                .frame(maxWidth: 360)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                // The library was read first: there's nothing to say.
                return
            }
            isShown = true
        }
    }

    /// "2 songs wait to import until it's read."
    private var waiting: String {
        songsToImport == 1
            ? "1 song waits to import until it's read."
            : "\(songsToImport) songs wait to import until it's read."
    }
}

#if DEBUG
    #Preview("Reading the library") {
        LibraryReading(songsToImport: 0)
            .frame(width: 560, height: 400)
    }

    #Preview("Reading the library, songs waiting to import") {
        LibraryReading(songsToImport: 3)
            .frame(width: 560, height: 400)
    }

    #Preview("Reading the library, dark") {
        LibraryReading(songsToImport: 1)
            .frame(width: 560, height: 400)
            .preferredColorScheme(.dark)
    }
#endif

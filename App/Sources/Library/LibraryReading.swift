import Library
import SwiftUI

/// What a window shows while its library is first read, before any screen
/// can: nothing for a second, as a read that quick would only flash, then
/// that the library is being read, so a slow or sleeping drive never
/// leaves the window blank; after ten seconds, where the library is and a
/// way to another, as a drive that never answers would leave the person
/// waiting with nothing to do. Import isn't behind it: its queue doesn't
/// wait for the read, so the window shows it when chosen.
struct LibraryReading: View {
    /// How far the read has gone on, as the person sees it.
    enum Phase: Comparable {
        /// Under a second: nothing shows.
        case started
        /// Being read.
        case reading
        /// Ten seconds or more.
        case takingLong
    }

    /// The songs added that wait their turn to import.
    let songsWaiting: Int
    /// The library being read.
    let library: LibraryLocation
    @State private var phase: Phase
    @State private var isChoosingAnother = false

    /// The read of `library`, `songsWaiting` songs waiting their turn to
    /// import, gone on as far as `phase`: just started, but in a preview.
    init(songsWaiting: Int, library: LibraryLocation, phase: Phase = .started) {
        self.songsWaiting = songsWaiting
        self.library = library
        _phase = State(initialValue: phase)
    }

    var body: some View {
        Group {
            if phase >= .reading {
                VStack(spacing: 12) {
                    ProgressView()
                        .accessibilityHidden(true)
                    VStack(spacing: 6) {
                        Text("Reading your library…").font(.title3)
                        if songsWaiting > 0 {
                            Self.wrapping(waiting)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if phase == .takingLong {
                        Self.wrapping(takingLong)
                        Button("Choose Another Library…") { isChoosingAnother = true }
                    }
                }
                .padding()
                .frame(maxWidth: 360)
            } else {
                Color.clear
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fileImporter(isPresented: $isChoosingAnother, allowedContentTypes: [.folder]) {
            if case .success(let folder) = $0 { Task { await StorageModel.choose(folder) } }
        }
        .task { await goOn() }
    }

    /// Moves on to reading after a second, then to taking long after ten,
    /// saying each to VoiceOver, as nothing else would: ended early once
    /// the library is read, or where a preview started further on.
    private func goOn() async {
        for (next, after) in [(Phase.reading, 1), (.takingLong, 9)] where phase < next {
            do {
                try await Task.sleep(for: .seconds(after))
            } catch {
                // The library was read first: there's nothing more to say.
                return
            }
            phase = next
            AccessibilityNotification.Announcement(
                next == .reading ? "Reading your library" : takingLong
            ).post()
        }
    }

    /// `sentence`, centered, as tall as its lines.
    private static func wrapping(_ sentence: String) -> some View {
        Text(sentence)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// "2 songs wait to import. Choose Import in the sidebar to see them."
    private var waiting: String {
        songsWaiting == 1
            ? "1 song waits to import. Choose Import in the sidebar to see it."
            : "\(songsWaiting) songs wait to import. Choose Import in the sidebar to see them."
    }

    /// Where the library is, and what to do: on a drive, named, as one
    /// asleep or disconnected is the likely cause.
    private var takingLong: String {
        guard let drive = library.driveName else {
            return "This is taking a while. You can keep waiting, or choose another library."
        }
        return "Your library is on “\(drive)”. If that drive is asleep or disconnected, "
            + "connect it, or choose another library."
    }
}

#if DEBUG
    private let onADrive = LibraryLocation(
        folder: URL(filePath: "/Volumes/Backup Drive/PracticeKit", directoryHint: .isDirectory))

    #Preview("Reading the library") {
        LibraryReading(songsWaiting: 0, library: onADrive, phase: .reading)
            .frame(width: 560, height: 400)
    }

    #Preview("Reading the library, songs waiting to import") {
        LibraryReading(songsWaiting: 3, library: onADrive, phase: .reading)
            .frame(width: 560, height: 400)
    }

    #Preview("Taking long, on a drive") {
        LibraryReading(songsWaiting: 1, library: onADrive, phase: .takingLong)
            .frame(width: 560, height: 400)
    }

    #Preview("Taking long, on the Mac, dark") {
        LibraryReading(
            songsWaiting: 0,
            library: LibraryLocation(
                folder: URL(filePath: "/Users/me/Music/PracticeKit", directoryHint: .isDirectory)),
            phase: .takingLong
        )
        .frame(width: 560, height: 400)
        .preferredColorScheme(.dark)
    }
#endif

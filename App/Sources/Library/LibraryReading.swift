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
    enum Phase: Comparable, CaseIterable {
        /// Under a second: nothing shows.
        case started
        /// Being read.
        case reading
        /// Ten seconds or more.
        case takingLong

        /// The phase of a read gone on `elapsed`.
        init(after elapsed: Duration) {
            self = Self.allCases.last { $0.from <= elapsed } ?? .started
        }

        /// How long a read has gone on as it reaches this phase.
        var from: Duration {
            switch self {
            case .started: .zero
            case .reading: .seconds(1)
            case .takingLong: .seconds(10)
            }
        }
    }

    /// The songs added that wait their turn to import.
    let songsWaiting: Int
    /// The library being read.
    let library: LibraryLocation
    /// When the read began.
    let since: ContinuousClock.Instant
    @State private var phase: Phase
    @State private var isChoosingAnother = false

    /// The read of `library` that began at `since`, `songsWaiting` songs
    /// waiting their turn to import: shown again, as after a visit to
    /// Import, it goes on where it was, never from the start.
    init(songsWaiting: Int, library: LibraryLocation, since: ContinuousClock.Instant) {
        self.songsWaiting = songsWaiting
        self.library = library
        self.since = since
        _phase = State(initialValue: Phase(after: .now - since))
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
        .choosingAnotherLibrary(isPresented: $isChoosingAnother)
        .task { await goOn() }
    }

    /// Moves on to reading a second after the read began, then to taking
    /// long ten seconds after, saying each to VoiceOver, as nothing else
    /// would: ended early once the library is read; a phase reached while
    /// the view wasn't shown is shown, not said again.
    private func goOn() async {
        for next in [Phase.reading, .takingLong] where phase < next {
            do {
                try await Task.sleep(until: since + next.from, clock: .continuous)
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

    /// `sentence`, centered, all its lines: given its height first, not
    /// fixed at it, which scrolled the sidebar as the sentence came.
    private static func wrapping(_ sentence: String) -> some View {
        Text(sentence)
            .multilineTextAlignment(.center)
            .layoutPriority(1)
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
        LibraryReading(songsWaiting: 0, library: onADrive, since: .now - .seconds(2))
            .frame(width: 560, height: 400)
    }

    #Preview("Reading the library, songs waiting to import") {
        LibraryReading(songsWaiting: 3, library: onADrive, since: .now - .seconds(2))
            .frame(width: 560, height: 400)
    }

    #Preview("Taking long, on a drive") {
        LibraryReading(songsWaiting: 1, library: onADrive, since: .now - .seconds(12))
            .frame(width: 560, height: 400)
    }

    #Preview("Taking long, on the Mac, dark") {
        LibraryReading(
            songsWaiting: 0,
            library: LibraryLocation(
                folder: URL(filePath: "/Users/me/Music/PracticeKit", directoryHint: .isDirectory)),
            since: .now - .seconds(12)
        )
        .frame(width: 560, height: 400)
        .preferredColorScheme(.dark)
    }
#endif

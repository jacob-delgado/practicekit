import Audio
import Library
import PracticeVocabulary
import SwiftUI

/// Says that songs in the library aren't listed, as PracticeKit no longer
/// has their details, and what Add Again brings back; offers Add Again,
/// which lists them all, and, for those it couldn't add, Show in Finder.
/// Shown above the window's player bar, beside the library's
/// problems; nothing when there are none. Blue, as an offer: the
/// problems' yellow says something failed.
struct SongsWithoutDetailsNotice: View {
    /// The sentence last said aloud by any window's notice, as every open
    /// window finds the same songs.
    @MainActor private static var announced: String?

    let notice: SongsWithoutDetails
    let addAgain: () -> Void
    let stop: () -> Void
    let putAway: () -> Void

    var body: some View {
        if notice.isShown {
            // Beside the sentence where there's room, under it where not.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    symbol
                    sentence
                        .frame(
                            minWidth: 0, idealWidth: 420, maxWidth: .infinity, alignment: .leading)
                    controls
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    symbol
                    VStack(alignment: .leading, spacing: 8) {
                        sentence
                        HStack { controls }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.blue.opacity(0.08))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Songs without details")
            // Said as it appears or changes: found by a read of the
            // library, never by anything the person did there.
            .onChange(of: notice.sentence, initial: true) { _, sentence in
                guard sentence != Self.announced else { return }
                Self.announced = sentence
                AccessibilityNotification.Announcement(sentence).post()
            }
            .onDisappear { Self.announced = nil }
        }
    }

    /// Bringing songs back, while it offers or adds; the library
    /// problems' sign once Add Again couldn't add some, as that's a
    /// failure, on the notice's own blue, so the two still read as two.
    private var symbol: some View {
        let failed = notice.phase == .someNotAdded
        return Image(
            systemName: failed ? "exclamationmark.triangle.fill" : "arrow.uturn.backward.circle"
        )
        .foregroundStyle(failed ? .yellow : .blue)
        .accessibilityHidden(true)
    }

    private var sentence: some View {
        Text(notice.sentence).fixedSize(horizontal: false, vertical: true)
    }

    /// What Add Again brings back, and what it can't: only what is heard
    /// in the tracks comes back (`SongFoundAgain`), the key as the song
    /// opens (`PlayerModel.keep(heard:)`), and a name from a mix export
    /// tagged or named. Tracks that may play quieter are said in the
    /// notice's sentence, as only some songs' are; what brings them back
    /// is said here, as a file imported again finds a song by its title,
    /// and a song without one isn't found (`SongPlace`).
    private static let addAgainHelp: String =
        "Lists each song again with its separated tracks. Its tempo and key, and how far the "
        + "recording is from A = 440 Hz, are heard again. Its name comes from a mix you "
        + "exported; without one, it's called “A song without a name” followed by its length, "
        + "for you to rename. A key, tempo, tuning or capo you set needs setting again. "
        + "Tracks an earlier PracticeKit made may play a little quieter until you import the "
        + "song's file again; a song still without a name comes in as a new song."

    /// Add Again, Show in Finder where the sentence asks, and Dismiss, or
    /// how far Add Again has got
    /// while it adds, and Stop.
    @ViewBuilder private var controls: some View {
        if let progress = notice.progress {
            ProgressView(value: progress)
                .frame(width: 120)
                .accessibilityLabel("Adding songs again")
            Button("Stop", action: stop)
                .help("Stop adding songs. Click Add Again later to add the rest.")
        } else {
            Button("Add Again", action: addAgain)
                .disabled(!notice.canAddAgain)
                .help(Self.addAgainHelp)
            if notice.offersShowInFinder {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting(notice.toShowInFinder)
                }
            }
            Button("Dismiss", systemImage: "xmark", action: putAway)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Dismiss. File › Add Songs Again still lists them.")
        }
    }
}

/// The notice across a window `width` wide, `count` songs found without
/// details, `keepingNoGain` of them with tracks made by an earlier
/// PracticeKit, after `then` has had its way with it.
@MainActor
private func noticePreview(
    _ count: Int, keepingNoGain: Int = 0, width: CGFloat = 760,
    then: (inout SongsWithoutDetails) throws -> Void = { _ in }
) -> some View {
    var notice = SongsWithoutDetails()
    let folder = URL(filePath: "/Music/PracticeKit/Songs/x")
    let tracks = folder.appending(path: "stems-x")
    notice.found(
        (0..<count).map { index in
            let gain = index < keepingNoGain ? nil : Decibels(-1.5)
            return SongFolderFound(
                id: SongID(), folder: folder,
                completeStems: [UUID(): StemFiles(in: tracks, storedGain: gain)])
        })
    do {
        try then(&notice)
    } catch {
        // A preview's own steps are refused only by a mistake in them,
        // and the notice then shows where it got to.
    }
    return SongsWithoutDetailsNotice(notice: notice, addAgain: {}, stop: {}, putAway: {})
        .frame(width: width)
}

#Preview("A song without details") {
    noticePreview(1)
}

#Preview("Three songs without details, dark") {
    noticePreview(3)
        .preferredColorScheme(.dark)
}

#Preview("Three songs without details, in a narrow window") {
    noticePreview(3, width: 480)
}

#Preview("A song whose tracks an earlier PracticeKit made") {
    noticePreview(1, keepingNoGain: 1)
}

#Preview("Three songs, two with tracks an earlier PracticeKit made, in a narrow window") {
    noticePreview(3, keepingNoGain: 2, width: 480)
}

#Preview("Adding three songs again, one added") {
    noticePreview(3) { notice in
        try notice.beginAdding()
        if let first = try notice.nextToAdd() { try notice.added(first.id) }
    }
}

#Preview("Two songs not added, their tracks unreadable") {
    noticePreview(2) { notice in
        try notice.beginAdding()
        try notice.couldNotAdd()
        try notice.couldNotAdd()
        try notice.finished()
    }
}

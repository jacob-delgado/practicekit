import AudioEngine
import Library
import SwiftUI

/// Says what couldn't be done in the library, and offers the way out:
/// Try Again for failed work; in Finder, the folders or song file it
/// couldn't open, or the damaged files it set aside; and the library
/// folder's setting for a journal that didn't open. Shown in every window
/// above the player bar; nothing when all is well.
struct LibraryProblemBanner: View {
    /// The message last said aloud by any notice, as every open window's
    /// shows the same problems.
    @MainActor private static var announced: String?

    let problems: LibraryProblems
    /// Shows the Library pane, where the library folder is chosen, when the
    /// banner is inside Settings; nil to open Settings.
    var showLibrary: (() -> Void)?
    @Environment(\.openSettings) private var openSettings
    @AppStorage(AppSettings.settingsPane, store: AppSettings.store)
    private var settingsPane = SettingsView.Pane.general

    var body: some View {
        if let message = problems.message {
            // Beside the sentence where there's room, under it where not
            // (a Settings pane, a sheet).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    symbol
                    sentence(message)
                        .frame(
                            minWidth: 0, idealWidth: 420, maxWidth: .infinity, alignment: .leading)
                    buttons
                }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    symbol
                    VStack(alignment: .leading, spacing: 8) {
                        sentence(message)
                        HStack { buttons }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.yellow.opacity(0.15))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Library problem")
            // Said as it appears or changes: it comes from work done
            // elsewhere, often a save the person just made. Every open
            // window's notice shows the same problems, so only the first
            // to show a message says it.
            .onChange(of: message, initial: true) { _, message in
                guard message != Self.announced else { return }
                Self.announced = message
                AccessibilityNotification.Announcement(message).post()
            }
            .onDisappear { Self.announced = nil }
        }
    }

    private var symbol: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(.yellow)
            .accessibilityHidden(true)
    }

    /// What's said, with its help: where damaged files were kept.
    private func sentence(_ message: String) -> some View {
        Text(message).fixedSize(horizontal: false, vertical: true)
            .help(problems.help ?? "")
    }

    /// Try Again for failed work; the library folder for a journal that
    /// didn't open, which stays said until it opens.
    @ViewBuilder private var buttons: some View {
        if !problems.toShowInFinder.isEmpty {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting(problems.toShowInFinder)
            }
            .help(problems.help ?? "")
        }
        if problems.canTryAgain {
            Button("Try Again") { problems.tryAgain() }
        }
        if problems.isNotOpened {
            Button("Choose Library Folder…") {
                if let showLibrary {
                    showLibrary()
                } else {
                    settingsPane = .library
                    openSettings()
                }
            }
        }
        if problems.canDismiss {
            Button("Dismiss", systemImage: "xmark") { problems.dismiss() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .help("Dismiss")
        }
    }
}

/// The banner across a window `width` wide, saying what `problems` holds;
/// its settings are the previews', not the app's.
@MainActor
private func bannerPreview(_ problems: LibraryProblems, width: CGFloat = 760) -> some View {
    LibraryProblemBanner(problems: problems)
        .frame(width: width)
}

/// Problems holding a save of "your goal" that failed.
@MainActor
private func failedSave() -> LibraryProblems {
    let problems = LibraryProblems()
    problems.attempt(.notSaved("your goal")) { throw CocoaError(.fileWriteOutOfSpace) }
    return problems
}

#Preview("A save that failed") {
    bannerPreview(failedSave())
}

#Preview("A save that failed, dark") {
    bannerPreview(failedSave())
        .preferredColorScheme(.dark)
}

#Preview("A song's folder that couldn't be opened") {
    let problems = LibraryProblems()
    problems.attempt(.songsNotListed(by: "the preview")) {
        throw LibraryProblems.FoldersNotOpened(
            ["Harbor Road"], in: URL(filePath: "/Music/PracticeKit", directoryHint: .isDirectory))
    }
    return bannerPreview(problems)
}

/// Problems after Sam's recorded takes, Sam removed, couldn't be deleted,
/// as `cause` says.
@MainActor
private func takesNotDeleted(
    _ cause: LibraryProblems.TakesNotDeleted.Cause
) -> LibraryProblems {
    let problems = LibraryProblems()
    problems.attempt(.notDeleted("Sam's recorded takes", of: "Sam's ID")) {
        throw LibraryProblems.TakesNotDeleted(of: "Sam", cause)
    }
    return problems
}

/// Sam's takes of Harbor Road, which couldn't be deleted.
private let samsTakesOfHarborRoad = LibraryProblems.TakesNotDeleted.Left(
    song: "Harbor Road", folder: harborRoad("takes/Sam"))

#Preview("A removed person's takes not deleted, the library not reached") {
    bannerPreview(takesNotDeleted(.libraryNotReached))
}

#Preview("A removed person's takes of a song not deleted") {
    bannerPreview(takesNotDeleted(.foldersLeft([samsTakesOfHarborRoad])))
}

#Preview("A removed person's takes of two songs not deleted, in Settings' width") {
    let nightDrive = LibraryProblems.TakesNotDeleted.Left(
        song: "Night Drive",
        folder: URL(filePath: "/Music/PracticeKit/Old/Night Drive/takes/Sam"))
    return bannerPreview(
        takesNotDeleted(.foldersLeft([samsTakesOfHarborRoad, nightDrive])), width: 480)
}

#Preview("Someone else's take not saved") {
    let problems = LibraryProblems()
    let alex = LibraryProblems.Owner(id: UUID(), name: "Alex")
    problems.personSwitched(to: alex)
    problems.owned(by: alex).say(
        .notSaved(
            "your take recorded along with Harbor Road",
            several: "of your takes recorded along with Harbor Road", naming: "Harbor Road"),
        as: UUID(), failedWith: CocoaError(.fileWriteOutOfSpace)
    ) {}
    problems.personSwitched(to: LibraryProblems.Owner(id: UUID(), name: "Sam"))
    return bannerPreview(problems)
}

#Preview("The list of people removed set aside as damaged") {
    let problems = LibraryProblems()
    problems.notePeopleRemovedDamaged(
        keptAs: "removed-people.damaged.json",
        in: URL(filePath: "/Music/PracticeKit/.practicekit", directoryHint: .isDirectory))
    return bannerPreview(problems)
}

/// Harbor Road's folder, in a preview's library.
private let harborRoadFolder = URL(
    filePath: "/Music/PracticeKit/Harbor Road", directoryHint: .isDirectory)

/// Harbor Road's `file`, in a preview's library.
private func harborRoad(_ file: String) -> URL {
    harborRoadFolder.appending(path: file)
}

/// Problems after the player couldn't read Harbor Road's `file`, named
/// `what`, and said so, with the player's reads.
@MainActor
private func unread(_ what: String, file: String) -> (LibraryProblems, SongFileReads) {
    let problems = LibraryProblems()
    let reads = SongFileReads(problems: problems)
    reads.read("Harbor Road's \(what)", file: harborRoad(file)) {
        throw CocoaError(.fileReadNoPermission)
    }
    reads.sayUnread()
    return (problems, reads)
}

#Preview("A song file that couldn't be read") {
    bannerPreview(unread("sections", file: "sections.json").0)
}

#Preview("A new section refused over sections that couldn't be read") {
    let (problems, reads) = unread("sections", file: "sections.json")
    _ = reads.allowsChange(to: harborRoad("sections.json"), .isNotMade)
    return bannerPreview(problems)
}

#Preview("A fader moved over a mix that couldn't be read, in a sheet's width") {
    let (problems, reads) = unread(SongSettings.whatItKeeps, file: "practice.json")
    reads.save(
        "mix", ofSong: "Harbor Road", file: harborRoad("practice.json"),
        ifUnread: .lastsUntilLeft
    ) {}
    return bannerPreview(problems, width: 480)
}

#Preview("A damaged file set aside") {
    let problems = LibraryProblems()
    problems.noteDamaged(
        "Harbor Road's sections", keptAs: "sections.damaged.json", in: harborRoadFolder)
    return bannerPreview(problems)
}

#Preview("Two damaged files set aside") {
    let problems = LibraryProblems()
    problems.noteDamaged(
        "Harbor Road's sections", keptAs: "sections.damaged.json", in: harborRoadFolder)
    problems.noteDamaged(
        "Harbor Road's chords", keptAs: "chords.damaged.json", in: harborRoadFolder)
    return bannerPreview(problems)
}

#Preview("Damaged files of two songs set aside") {
    let problems = LibraryProblems()
    problems.noteDamaged(
        "Harbor Road's sections", keptAs: "sections.damaged.json", in: harborRoadFolder)
    problems.noteDamaged(
        "Morning Light's key name", keptAs: "key.damaged.json",
        in: URL(filePath: "/Music/PracticeKit/Morning Light", directoryHint: .isDirectory))
    return bannerPreview(problems)
}

#Preview("Two damaged files set aside, in a sheet's width") {
    let problems = LibraryProblems()
    problems.noteDamaged(
        "Harbor Road's sections", keptAs: "sections.damaged.json", in: harborRoadFolder)
    problems.noteDamaged(
        "Harbor Road's chords", keptAs: "chords.damaged.json", in: harborRoadFolder)
    return bannerPreview(problems, width: 480)
}

#Preview("A journal that didn't open") {
    let problems = LibraryProblems()
    problems.noteNotOpened()
    return bannerPreview(problems)
}

#Preview("A journal that didn't open, narrow") {
    let problems = LibraryProblems()
    problems.noteNotOpened()
    return bannerPreview(problems, width: 460)
}

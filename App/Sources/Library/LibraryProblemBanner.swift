import Library
import SwiftUI

/// Says what couldn't be done in the library, and offers the way out:
/// Try Again for failed work, in Finder the folders it couldn't open or
/// change, or what it tells of, and where to free space on a full drive.
/// Shown in every window above the player bar; nothing when all is well.
struct LibraryProblemBanner: View {
    /// The message last said aloud by any notice, as every open window's
    /// shows the same problems.
    @MainActor private static var announced: String?

    let problems: LibraryProblems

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

    /// What's said.
    private func sentence(_ message: String) -> some View {
        Text(message).fixedSize(horizontal: false, vertical: true)
    }

    /// Show in Finder, where to free space, Try Again for failed work,
    /// and Dismiss.
    @ViewBuilder private var buttons: some View {
        if !problems.toShowInFinder.isEmpty {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting(problems.toShowInFinder)
            }
        }
        if let disk = problems.spaceToFree { FreeUpSpaceButton(disk: disk) }
        if problems.canTryAgain {
            Button("Try Again") { problems.tryAgain() }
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

#Preview("A change the journal refused as invalid") {
    let problems = LibraryProblems { _ in .refusedAsInvalid }
    problems.attempt(.notSaved("your goal")) {
        throw CocoaError(.validationMissingMandatoryProperty)
    }
    return bannerPreview(problems)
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
    problems.attempt(.notDeleted("Sam's recordings", of: "Sam's ID")) {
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

#Preview("Takes of a person removed, their name gone, of a song not deleted") {
    let problems = LibraryProblems()
    problems.attempt(.notDeleted("a removed person's recordings", of: "their ID")) {
        throw LibraryProblems.TakesNotDeleted(of: nil, .foldersLeft([samsTakesOfHarborRoad]))
    }
    return bannerPreview(problems)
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

/// Problems holding a take of Harbor Road that couldn't be saved, for
/// `failure`.
@MainActor
private func takeNotSaved(_ failure: LibraryProblems.TakeFolderFailure) -> LibraryProblems {
    let problems = LibraryProblems()
    problems.say(
        .notSaved(
            "your take recorded along with Harbor Road",
            several: "of your takes recorded along with Harbor Road", naming: "Harbor Road"),
        as: UUID(), failedWith: failure
    ) { throw failure }
    return problems
}

#Preview("A take not saved, its folder locked") {
    bannerPreview(takeNotSaved(.notAllowed(folder: harborRoad("takes"))))
}

#Preview("A take not saved, another drive full, in Settings' width") {
    let backup = LibraryLocation.Disk.other(
        named: "Backup", at: URL(filePath: "/Volumes/Backup", directoryHint: .isDirectory))
    return bannerPreview(takeNotSaved(.diskFull(backup)), width: 480)
}

/// Harbor Road's `file`, in a preview's library.
private func harborRoad(_ file: String) -> URL {
    URL(filePath: "/Music/PracticeKit/Harbor Road", directoryHint: .isDirectory)
        .appending(path: file)
}

/// Problems telling of two takes a journal opened let go, their
/// recordings kept in Harbor Road's folder.
@MainActor
private func takesUnlisted() -> LibraryProblems {
    let problems = LibraryProblems()
    let takes = harborRoad("takes/Sam")
    problems.tell(
        "Two takes you recorded before starting over or choosing another library won't be "
            + "listed. Their recordings are still in their songs' folders: click Show in Finder "
            + "to see them, then press Space to listen to one.",
        showing: [takes.appending(path: "1.flac"), takes.appending(path: "2.flac")])
    return problems
}

#Preview("Takes recorded before starting over, not listed") {
    bannerPreview(takesUnlisted())
}

#Preview("Takes recorded before starting over, not listed, in a sheet's width") {
    bannerPreview(takesUnlisted(), width: 480)
}

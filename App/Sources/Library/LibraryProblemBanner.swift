import Library
import SwiftUI

/// Says what couldn't be done in the library, and offers the way out:
/// Try Again for failed work, a folder that couldn't be opened in Finder,
/// and the library folder's setting for a journal that didn't open. Shown
/// in every window above the player bar; nothing when all is well.
struct LibraryProblemBanner: View {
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
        }
    }

    private var symbol: some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .foregroundStyle(.yellow)
            .accessibilityHidden(true)
    }

    private func sentence(_ message: String) -> some View {
        Text(message).fixedSize(horizontal: false, vertical: true)
    }

    /// Try Again for failed work; the library folder for a journal that
    /// didn't open, which stays said until it opens.
    @ViewBuilder private var buttons: some View {
        if let folder = problems.folderToShow {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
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
        .defaultAppStorage(.previews)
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

#Preview("A folder that couldn't be opened") {
    let problems = LibraryProblems()
    problems.attempt(.songsNotListed) {
        throw LibraryProblems.FoldersNotOpened(
            ["Old Songs"], in: URL(filePath: "/Music/PracticeKit", directoryHint: .isDirectory))
    }
    return bannerPreview(problems)
}

#Preview("A save over a file that couldn't be read") {
    let problems = LibraryProblems()
    let sections = URL(filePath: "/Music/PracticeKit/Harbor Road/sections.json")
    problems.readSongFile("Harbor Road's sections", file: sections) {
        throw CocoaError(.fileReadNoPermission)
    }
    problems.attempt(.notSaved("Harbor Road's sections", of: sections)) {}
    return bannerPreview(problems)
}

#Preview("A damaged file set aside") {
    let problems = LibraryProblems()
    problems.noteDamaged("Harbor Road's sections", keptAs: "sections.damaged.json")
    return bannerPreview(problems)
}

#Preview("Two damaged files set aside") {
    let problems = LibraryProblems()
    problems.noteDamaged("Harbor Road's sections", keptAs: "sections.damaged.json")
    problems.noteDamaged("Harbor Road's chords", keptAs: "chords.damaged.json")
    return bannerPreview(problems)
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

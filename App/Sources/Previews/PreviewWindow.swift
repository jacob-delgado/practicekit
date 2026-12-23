#if DEBUG
    import Journal
    import Library
    import Pipeline
    import SwiftUI

    /// The window on a new library in a temporary folder, `width` by
    /// `height`, with `songs` written into it, showing `start`, after
    /// `setUp` has had its way with the library's problems. Sam practices,
    /// having said no to online lookups, so nothing asks first or goes
    /// online, and played `practiced` for ten minutes an hour ago; their
    /// practice history's update shows as `practiceHistory`, if it is
    /// given. No tuner: the window then skips the launch tuner and its
    /// microphone.
    @MainActor
    func mainWindowPreview(
        songs: [Song] = [], showing start: SidebarItem? = .today, width: CGFloat = 1100,
        height: CGFloat = 760, practiced: Song? = nil,
        practiceHistory: DerivedFacts.State? = nil,
        setUp: (LibraryProblems) -> Void = { _ in }
    ) -> some View {
        let open = OpenLibrary.empty()
        let journal = OpenJournal.preview(on: open) { journal in
            let sam = try journal.addPerson(named: "Sam", role: .student)
            try journal.setOnlineLookups(OnlineLookups(), for: sam, at: .now)
            try PreviewLibrary.writeSongs(songs, into: open.location, knownBy: journal)
            if let practiced {
                try journal.recordPlay(
                    of: practiced.id, for: sam, from: .now - 3_600, seconds: 600)
            }
        }
        setUp(open.problems)
        _ = journal?.practiceHistory.previewing(practiceHistory)
        return Group {
            if let journal {
                MainWindow(
                    open: open, journal: journal, trash: .preview,
                    separation: SeparationModel(showing: .ready(PreviewLibrary.folder)),
                    showing: start)
            } else {
                JournalScreen(problem: .notOpened(.couldNotOpen), actions: .preview)
            }
        }
        .environment(MetronomeModel(offline: true))
        .frame(width: width, height: height)
    }
#endif
